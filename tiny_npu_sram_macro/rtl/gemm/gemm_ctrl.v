// =============================================================================
// GEMM Tiling Controller (INT8 only) — Pure Verilog-2001
// =============================================================================
`default_nettype none

module gemm_ctrl #(
    parameter ARRAY_M     = 16,
    parameter ARRAY_N     = 16,
    parameter DATA_W      = 8,
    parameter ACC_W       = 32,
    parameter SRAM_ADDR_W = 16
)(
    input  wire                              clk,
    input  wire                              rst_n,
    // Command interface
    input  wire                              cmd_valid,
    input  wire  [15:0]                      cmd_src0,
    input  wire  [15:0]                      cmd_src1,
    input  wire  [15:0]                      cmd_dst,
    input  wire  [15:0]                      cmd_M,
    input  wire  [15:0]                      cmd_N,
    input  wire  [15:0]                      cmd_K,
    input  wire  [7:0]                       cmd_flags,
    input  wire  [15:0]                      cmd_imm,
    // SRAM0 interface (Port 0 Read / Port 1 Write)
    output reg                               sram_rd_en,
    output reg   [SRAM_ADDR_W-1:0]           sram_rd_addr,
    input  wire  [DATA_W-1:0]                sram_rd_data,
    output reg                               sram_wr_en,
    output reg   [SRAM_ADDR_W-1:0]           sram_wr_addr,
    output reg   [DATA_W-1:0]                sram_wr_data,
    // ACC SRAM interface (partial sum for multi-K tiling)
    output reg                               acc_rd_en,
    output reg   [7:0]                       acc_rd_addr,
    input  wire  signed [ACC_W-1:0]          acc_rd_data,
    output reg                               acc_wr_en,
    output reg   [7:0]                       acc_wr_addr,
    output reg   signed [ACC_W-1:0]          acc_wr_data,
    // Systolic Array interface (INT8 -> INT32)
    output reg                               sa_clear,
    output reg                               sa_en,
    output reg   [ARRAY_M*DATA_W-1:0]        sa_a_col,
    output reg   [ARRAY_N*DATA_W-1:0]        sa_b_row,
    input  wire  [ARRAY_M*ARRAY_N*ACC_W-1:0] sa_acc,
    // Status
    output reg                               busy,
    output reg                               done
);
    `include "npu_pkg.vh"
    `include "isa_pkg.vh"

    // FSM states
    localparam [3:0]
        ST_IDLE       = 4'd0,
        ST_SETUP      = 4'd1,
        ST_TILE_SETUP = 4'd2,
        ST_LOAD_A     = 4'd3,
        ST_LOAD_B     = 4'd4,
        ST_CLEAR      = 4'd5,
        ST_STREAM     = 4'd6,
        ST_STORE      = 4'd7,
        ST_TILE_NEXT  = 4'd8,
        ST_DONE       = 4'd9;

    // Control & tiling registers
    reg [3:0]  state, state_next;
    reg [15:0] r_src0, r_src1, r_dst;
    reg [15:0] r_M, r_N, r_K;
    reg        r_transpose_b;
    reg        r_do_requant;
    reg [7:0]  r_scale, r_shift;
    reg [4:0]  m_eff, n_eff, k_eff;
    reg [7:0]  m_tile_r, n_tile_r, k_tile_r;
    reg [7:0]  m_tiles_r, n_tiles_r, k_tiles_r;
    reg [15:0] a_tile_base, b_tile_base, c_tile_base;
    reg        store_phase;

    // Tile buffers (INT8: 16x16 each)
    reg signed [DATA_W-1:0] buf_a [0:ARRAY_M*ARRAY_N-1];
    reg signed [DATA_W-1:0] buf_b [0:ARRAY_N*ARRAY_N-1];

    // Counters
    reg [4:0]  load_row, load_col;
    reg        load_phase;
    reg [5:0]  stream_cnt;
    reg [5:0]  stream_total;
    reg [4:0]  store_row, store_col;

    // State register
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= ST_IDLE;
        else
            state <= state_next;
    end

    // Multi-K tile flags
    wire multi_k      = (k_tiles_r > 8'd1);
    wire last_k_tile  = (k_tile_r == k_tiles_r - 8'd1);
    wire first_k_tile = (k_tile_r == 8'd0);

    // Next-state logic
    always @(*) begin
        state_next = state;
        case (state)
            ST_IDLE: begin
                if (cmd_valid)
                    state_next = ST_SETUP;
            end
            ST_SETUP: begin
                state_next = ST_TILE_SETUP;
            end
            ST_TILE_SETUP: begin
                state_next = ST_LOAD_A;
            end
            ST_LOAD_A: begin
                if (load_phase && load_row == m_eff - 5'd1 && load_col == k_eff - 5'd1)
                    state_next = ST_LOAD_B;
            end
            ST_LOAD_B: begin
                if (load_phase && load_row == k_eff - 5'd1 && load_col == n_eff - 5'd1)
                    state_next = ST_CLEAR;
            end
            ST_CLEAR: begin
                state_next = ST_STREAM;
            end
            ST_STREAM: begin
                if (stream_cnt == stream_total)
                    state_next = ST_STORE;
            end
            ST_STORE: begin
                if (!multi_k || first_k_tile) begin
                    if (store_row == m_eff - 5'd1 && store_col == n_eff - 5'd1)
                        state_next = ST_TILE_NEXT;
                end else begin
                    if (store_phase && store_row == m_eff - 5'd1 && store_col == n_eff - 5'd1)
                        state_next = ST_TILE_NEXT;
                end
            end
            ST_TILE_NEXT: begin
                if (k_tile_r < k_tiles_r - 8'd1)
                    state_next = ST_TILE_SETUP;
                else if (n_tile_r < n_tiles_r - 8'd1)
                    state_next = ST_TILE_SETUP;
                else if (m_tile_r < m_tiles_r - 8'd1)
                    state_next = ST_TILE_SETUP;
                else
                    state_next = ST_DONE;
            end
            ST_DONE: begin
                state_next = ST_IDLE;
            end
            default: state_next = ST_IDLE;
        endcase
    end

    // ACC SRAM address & selected PE accumulator for current store element
    wire [7:0] acc_elem_addr = {3'b0, store_row} * {3'b0, n_eff} + {3'b0, store_col};
    wire [7:0] store_pe_idx  = {store_row[3:0], 4'b0} + {4'b0, store_col[3:0]};
    wire signed [ACC_W-1:0] cur_sa_acc = $signed(sa_acc[store_pe_idx*ACC_W +: ACC_W]);

    integer i, j;
    integer idx_a, idx_b;
    integer stream_cnt_i, m_eff_i, n_eff_i, k_eff_i;

    // Output logic
    always @(*) begin
        idx_a        = 0;
        idx_b        = 0;
        stream_cnt_i = stream_cnt;
        m_eff_i      = m_eff;
        n_eff_i      = n_eff;
        k_eff_i      = k_eff;
        sram_rd_en   = 1'b0;
        sram_rd_addr = {SRAM_ADDR_W{1'b0}};
        sram_wr_en   = 1'b0;
        sram_wr_addr = {SRAM_ADDR_W{1'b0}};
        sram_wr_data = {DATA_W{1'b0}};
        sa_clear     = 1'b0;
        sa_en        = 1'b0;
        busy         = (state != ST_IDLE);
        done         = 1'b0;
        acc_rd_en    = 1'b0;
        acc_rd_addr  = 8'd0;
        acc_wr_en    = 1'b0;
        acc_wr_addr  = 8'd0;
        acc_wr_data  = {ACC_W{1'b0}};
        sa_a_col     = {(ARRAY_M*DATA_W){1'b0}};
        sa_b_row     = {(ARRAY_N*DATA_W){1'b0}};

        case (state)
            ST_IDLE: begin
                busy = 1'b0;
            end

            ST_LOAD_A: begin
                if (!load_phase) begin
                    sram_rd_en   = 1'b1;
                    sram_rd_addr = a_tile_base + {11'b0, load_row} * r_K + {11'b0, load_col};
                end
            end

            ST_LOAD_B: begin
                if (!load_phase) begin
                    sram_rd_en = 1'b1;
                    if (r_transpose_b)
                        sram_rd_addr = b_tile_base + {11'b0, load_col} * r_K + {11'b0, load_row};
                    else
                        sram_rd_addr = b_tile_base + {11'b0, load_row} * r_N + {11'b0, load_col};
                end
            end

            ST_CLEAR: begin
                sa_clear = 1'b1;
            end

            ST_STREAM: begin
                sa_en = 1'b1;
                for (i = 0; i < ARRAY_M; i = i + 1) begin
                    idx_a = stream_cnt_i - i;
                    if (idx_a >= 0 && idx_a < k_eff_i && i < m_eff_i)
                        sa_a_col[i*DATA_W +: DATA_W] = buf_a[i*ARRAY_N + idx_a];
                    else
                        sa_a_col[i*DATA_W +: DATA_W] = {DATA_W{1'b0}};
                end
                for (j = 0; j < ARRAY_N; j = j + 1) begin
                    idx_b = stream_cnt_i - j;
                    if (idx_b >= 0 && idx_b < k_eff_i && j < n_eff_i)
                        sa_b_row[j*DATA_W +: DATA_W] = buf_b[idx_b*ARRAY_N + j];
                    else
                        sa_b_row[j*DATA_W +: DATA_W] = {DATA_W{1'b0}};
                end
            end

            ST_STORE: begin
                if (!multi_k) begin
                    // Single K-tile: write directly to SRAM0
                    sram_wr_en   = 1'b1;
                    sram_wr_addr = c_tile_base + {11'b0, store_row} * r_N + {11'b0, store_col};
                    if (r_do_requant)
                        sram_wr_data = requantize(cur_sa_acc, r_scale, r_shift);
                    else
                        sram_wr_data = saturate_i8(cur_sa_acc);
                end else if (first_k_tile) begin
                    // First K-tile of multi-K: write partial sum to ACC SRAM
                    acc_wr_en   = 1'b1;
                    acc_wr_addr = acc_elem_addr;
                    acc_wr_data = cur_sa_acc;
                end else begin
                    // Middle or last K-tile: read-modify-write ACC SRAM
                    if (!store_phase) begin
                        acc_rd_en   = 1'b1;
                        acc_rd_addr = acc_elem_addr;
                    end else if (last_k_tile) begin
                        sram_wr_en   = 1'b1;
                        sram_wr_addr = c_tile_base + {11'b0, store_row} * r_N + {11'b0, store_col};
                        if (r_do_requant)
                            sram_wr_data = requantize(acc_rd_data + cur_sa_acc, r_scale, r_shift);
                        else
                            sram_wr_data = saturate_i8(acc_rd_data + cur_sa_acc);
                    end else begin
                        acc_wr_en   = 1'b1;
                        acc_wr_addr = acc_elem_addr;
                        acc_wr_data = acc_rd_data + cur_sa_acc;
                    end
                end
            end

            ST_DONE: begin
                done = 1'b1;
            end

            default: ;
        endcase
    end

    // Tiling helper wires
    wire [15:0] m_remain_w   = r_M - {8'b0, m_tile_r} * 16'd16;
    wire [15:0] n_remain_w   = r_N - {8'b0, n_tile_r} * 16'd16;
    wire [15:0] k_remain_w   = r_K - {8'b0, k_tile_r} * 16'd16;
    wire [15:0] m_tiles_calc = (r_M + 16'd15) >> 4;
    wire [15:0] n_tiles_calc = (r_N + 16'd15) >> 4;
    wire [15:0] k_tiles_calc = (r_K + 16'd15) >> 4;

    integer rst_idx;

    // Sequential datapath & counters
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r_src0        <= 16'd0;
            r_src1        <= 16'd0;
            r_dst         <= 16'd0;
            r_M           <= 16'd0;
            r_N           <= 16'd0;
            r_K           <= 16'd0;
            r_transpose_b <= 1'b0;
            r_do_requant  <= 1'b0;
            r_scale       <= 8'd0;
            r_shift       <= 8'd0;
            m_eff         <= 5'd0;
            n_eff         <= 5'd0;
            k_eff         <= 5'd0;
            m_tile_r      <= 8'd0;
            n_tile_r      <= 8'd0;
            k_tile_r      <= 8'd0;
            m_tiles_r     <= 8'd0;
            n_tiles_r     <= 8'd0;
            k_tiles_r     <= 8'd0;
            a_tile_base   <= 16'd0;
            b_tile_base   <= 16'd0;
            c_tile_base   <= 16'd0;
            store_phase   <= 1'b0;
            load_row      <= 5'd0;
            load_col      <= 5'd0;
            load_phase    <= 1'b0;
            stream_cnt    <= 6'd0;
            stream_total  <= 6'd0;
            store_row     <= 5'd0;
            store_col     <= 5'd0;
            for (rst_idx = 0; rst_idx < ARRAY_M * ARRAY_N; rst_idx = rst_idx + 1) begin
                buf_a[rst_idx] <= {DATA_W{1'b0}};
            end
            for (rst_idx = 0; rst_idx < ARRAY_N * ARRAY_N; rst_idx = rst_idx + 1) begin
                buf_b[rst_idx] <= {DATA_W{1'b0}};
            end
        end else begin
            case (state)
                ST_IDLE: begin
                    if (cmd_valid) begin
                        r_src0        <= cmd_src0;
                        r_src1        <= cmd_src1;
                        r_dst         <= cmd_dst;
                        r_M           <= cmd_M;
                        r_N           <= cmd_N;
                        r_K           <= cmd_K;
                        r_transpose_b <= cmd_flags[FLAG_TRANSPOSE_B];
                        r_do_requant  <= cmd_flags[FLAG_REQUANT];
                        r_scale       <= cmd_imm[7:0];
                        r_shift       <= cmd_imm[15:8];
                    end
                end

                ST_SETUP: begin
                    m_tiles_r <= m_tiles_calc[7:0];
                    n_tiles_r <= n_tiles_calc[7:0];
                    k_tiles_r <= k_tiles_calc[7:0];
                    m_tile_r  <= 8'd0;
                    n_tile_r  <= 8'd0;
                    k_tile_r  <= 8'd0;
                end

                ST_TILE_SETUP: begin
                    m_eff <= (m_remain_w < 16'd16) ? m_remain_w[4:0] : 5'd16;
                    n_eff <= (n_remain_w < 16'd16) ? n_remain_w[4:0] : 5'd16;
                    k_eff <= (k_remain_w < 16'd16) ? k_remain_w[4:0] : 5'd16;

                    a_tile_base <= r_src0 + {4'b0, m_tile_r, 4'b0} * r_K + {4'b0, k_tile_r, 4'b0};
                    if (r_transpose_b)
                        b_tile_base <= r_src1 + {4'b0, n_tile_r, 4'b0} * r_K + {4'b0, k_tile_r, 4'b0};
                    else
                        b_tile_base <= r_src1 + {4'b0, k_tile_r, 4'b0} * r_N + {4'b0, n_tile_r, 4'b0};
                    c_tile_base <= r_dst + {4'b0, m_tile_r, 4'b0} * r_N + {4'b0, n_tile_r, 4'b0};

                    load_row    <= 5'd0;
                    load_col    <= 5'd0;
                    load_phase  <= 1'b0;
                    stream_cnt  <= 6'd0;
                    store_row   <= 5'd0;
                    store_col   <= 5'd0;
                    store_phase <= 1'b0;
                end

                ST_LOAD_A: begin
                    if (!load_phase) begin
                        load_phase <= 1'b1;
                    end else begin
                        buf_a[load_row * ARRAY_N + load_col] <= $signed(sram_rd_data);
                        load_phase <= 1'b0;
                        if (load_col == k_eff - 5'd1) begin
                            load_col <= 5'd0;
                            if (load_row == m_eff - 5'd1)
                                load_row <= 5'd0;
                            else
                                load_row <= load_row + 5'd1;
                        end else begin
                            load_col <= load_col + 5'd1;
                        end
                    end
                end

                ST_LOAD_B: begin
                    if (!load_phase) begin
                        load_phase <= 1'b1;
                    end else begin
                        buf_b[load_row * ARRAY_N + load_col] <= $signed(sram_rd_data);
                        load_phase <= 1'b0;
                        if (load_col == n_eff - 5'd1) begin
                            load_col <= 5'd0;
                            if (load_row == k_eff - 5'd1)
                                load_row <= 5'd0;
                            else
                                load_row <= load_row + 5'd1;
                        end else begin
                            load_col <= load_col + 5'd1;
                        end
                    end
                end

                ST_CLEAR: begin
                    stream_cnt   <= 6'd0;
                    stream_total <= {1'b0, k_eff} + {1'b0, m_eff} + {1'b0, n_eff} - 6'd1;
                end

                ST_STREAM: begin
                    stream_cnt <= stream_cnt + 6'd1;
                end

                ST_STORE: begin
                    if (!multi_k || first_k_tile) begin
                        if (store_col == n_eff - 5'd1) begin
                            store_col <= 5'd0;
                            store_row <= store_row + 5'd1;
                        end else begin
                            store_col <= store_col + 5'd1;
                        end
                    end else begin
                        if (!store_phase) begin
                            store_phase <= 1'b1;
                        end else begin
                            store_phase <= 1'b0;
                            if (store_col == n_eff - 5'd1) begin
                                store_col <= 5'd0;
                                store_row <= store_row + 5'd1;
                            end else begin
                                store_col <= store_col + 5'd1;
                            end
                        end
                    end
                end

                ST_TILE_NEXT: begin
                    if (k_tile_r < k_tiles_r - 8'd1) begin
                        k_tile_r <= k_tile_r + 8'd1;
                    end else begin
                        k_tile_r <= 8'd0;
                        if (n_tile_r < n_tiles_r - 8'd1) begin
                            n_tile_r <= n_tile_r + 8'd1;
                        end else begin
                            n_tile_r <= 8'd0;
                            if (m_tile_r < m_tiles_r - 8'd1)
                                m_tile_r <= m_tile_r + 8'd1;
                        end
                    end
                end

                default: ;
            endcase
        end
    end

endmodule

`default_nettype wire

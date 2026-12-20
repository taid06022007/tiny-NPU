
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
    // giao tiep giua CPU va IP core gemm
    // Command interface 
    input  wire                              cmd_valid,
    input  wire  [15:0]                      cmd_src0,  // địa chỉ gốc của mảng A
    input  wire  [15:0]                      cmd_src1, // địa chỉ gốc của mảng B
    input  wire  [15:0]                      cmd_dst, // địa chỉ gốc mảng C để đẩy data vào
    // kich thuoc ma tran
    input  wire  [15:0]                      cmd_M,
    input  wire  [15:0]                      cmd_N,
    input  wire  [15:0]                      cmd_K,
    input  wire  [7:0]                       cmd_flags,
    input  wire  [15:0]                      cmd_imm,
    // giao tiep giua SRAM va gemm_ctrl Port 0 để đọc 
    output reg                               sram_rd_en,
    output reg   [SRAM_ADDR_W-1:0]           sram_rd_addr,
    input  wire  [DATA_W-1:0]                sram_rd_data,
    // port 1 để ghi data 
    output reg                               sram_wr_en,
    output reg   [SRAM_ADDR_W-1:0]           sram_wr_addr,
    output reg   [DATA_W-1:0]                sram_wr_data,
    // các ctin hiệu , đi ra ngoài gửi tới accsram
    output reg                               acc_rd_en,
    output reg   [7:0]                       acc_rd_addr,
    input  wire  signed [ACC_W-1:0]          acc_rd_data,
    output reg                               acc_wr_en,
    output reg   [7:0]                       acc_wr_addr,
    output reg   signed [ACC_W-1:0]          acc_wr_data,
    // khi su dung verilog 2001 , phai dai phang sang day 1D 
    output reg                               sa_clear, // xóa data hiện có trong Systolic array
    output reg                               sa_en, // cấp quyền sử dụng các khối PE trong Systolic array
    // sa_a_col , sa_a_row khoảng 16x8 bit ( 16 byte tương đương 16 ô) 
    // sử dụng để đẩy data sang bên lề trái và lề trên 
    output reg   [ARRAY_M*DATA_W-1:0]        sa_a_col,
    output reg   [ARRAY_N*DATA_W-1:0]        sa_b_row,
    // 256x32 bit của systoclic array 
    input  wire  [ARRAY_M*ARRAY_N*ACC_W-1:0] sa_acc,
    // để cấp quyền sử dụng bus SRAM và thông báo done 
    output reg                               busy,
    output reg                               done
);
    `include "npu_pkg.vh"
    `include "isa_pkg.vh"

    // state machine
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

    // các thanh ghi để lưu giá trị 
    reg [3:0]  state, state_next;
    reg [15:0] r_src0, r_src1, r_dst;
    reg [15:0] r_M, r_N, r_K;
    reg        r_transpose_b;
    reg        r_do_requant;
    reg [7:0]  r_scale, r_shift;
    reg [4:0]  m_eff, n_eff, k_eff; // kích thước thực tế của ma trận khối hiện tại
    reg [7:0]  m_tile_r, n_tile_r, k_tile_r;     // title hiện tại 
    reg [7:0]  m_tiles_r, n_tiles_r, k_tiles_r;  // tổng title sau khi đã chia 16
    // title base address của từng ma trận khối , tìm cái này trước rồi mới đi sâu vào từng ma trận
    reg [15:0] a_tile_base, b_tile_base, c_tile_base;
    // sử dụng trong ST STORE lưu trạng thái
    reg        store_phase;

    // 2 thanh ghi nạp 2 ma trận khối từ SRAM vào gemm_ctrl
    reg signed [DATA_W-1:0] buf_a [0:ARRAY_M*ARRAY_N-1];
    reg signed [DATA_W-1:0] buf_b [0:ARRAY_N*ARRAY_N-1];

    // Counters
    reg [4:0]  load_row, load_col;  // load dòng và cột của ma trận khối đc chọn từ A và B (16x16) vào buffer 
    reg        load_phase;          // 0 là gửi addr , 1 là lấy data
    reg [5:0]  stream_cnt;          // bit đếm
    reg [5:0]  stream_total;        // k_eff + m_eff + n_eff - 1 tổng số lần phải đếm
    reg [4:0]  store_row, store_col; // đây là load dòng và cột của ACC_SRAM

    // State Memory
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= ST_IDLE;
        else
            state <= state_next;
    end

    // khối tính toán liên tục để xác định ST_STORE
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

    // OUTPUT LOGIC 
    always @(*) begin
        // Defaults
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
                // INT8 streaming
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
                    // === Single K-tile ===
                    sram_wr_en   = 1'b1;
                    sram_wr_addr = c_tile_base + {11'b0, store_row} * r_N + {11'b0, store_col};
                    if (r_do_requant)
                        sram_wr_data = requantize(cur_sa_acc, r_scale, r_shift);
                    else
                        sram_wr_data = saturate_i8(cur_sa_acc);
                end else if (first_k_tile) begin
                    // === First K-tile of multi-K: write partial sum to ACC SRAM ===
                    acc_wr_en   = 1'b1;
                    acc_wr_addr = acc_elem_addr;
                    acc_wr_data = cur_sa_acc;
                end else begin
                    // === Middle or last K-tile: read-modify-write ACC SRAM ===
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

    // các mạch combitional tính toán phụ trợ cho ST_TITLE_SETUP , để xác định m/n/k eff tại từng thời điểm 
    wire [15:0] m_remain_w   = r_M - {8'b0, m_tile_r} * 16'd16;
    wire [15:0] n_remain_w   = r_N - {8'b0, n_tile_r} * 16'd16;
    wire [15:0] k_remain_w   = r_K - {8'b0, k_tile_r} * 16'd16;
    wire [15:0] m_tiles_calc = (r_M + 16'd15) >> 4;
    wire [15:0] n_tiles_calc = (r_N + 16'd15) >> 4;
    wire [15:0] k_tiles_calc = (r_K + 16'd15) >> 4;

    integer rst_idx;

    // các register này được thay đổi , đây là khối cập nhật trạng thái , và bộ đếm 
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
                    // cập nhật 1 lần
                    m_tiles_r <= m_tiles_calc[7:0];
                    n_tiles_r <= n_tiles_calc[7:0];
                    k_tiles_r <= k_tiles_calc[7:0];
                    // cập nhập chỉ số của ma trận khối A,B cần đưa vào buffer 
                    m_tile_r  <= 8'd0;
                    n_tile_r  <= 8'd0;
                    k_tile_r  <= 8'd0;
                end

                ST_TILE_SETUP: begin
                    // chỉ số hiệu dụng thực sự của từng data trong ma trân khối bên trong 
                    m_eff <= (m_remain_w < 16'd16) ? m_remain_w[4:0] : 5'd16;
                    n_eff <= (n_remain_w < 16'd16) ? n_remain_w[4:0] : 5'd16;
                    k_eff <= (k_remain_w < 16'd16) ? k_remain_w[4:0] : 5'd16;

                    //  Bắt đầu tính địa chỉ ma trận khối A và B gốc trước 
                    a_tile_base <= r_src0 + {4'b0, m_tile_r, 4'b0} * r_K + {4'b0, k_tile_r, 4'b0};
                    if (r_transpose_b)
                        b_tile_base <= r_src1 + {4'b0, n_tile_r, 4'b0} * r_K + {4'b0, k_tile_r, 4'b0};
                    else
                        b_tile_base <= r_src1 + {4'b0, k_tile_r, 4'b0} * r_N + {4'b0, n_tile_r, 4'b0};
                    c_tile_base <= r_dst + {4'b0, m_tile_r, 4'b0} * r_N + {4'b0, n_tile_r, 4'b0};

                    // bắt đầu reset các register để lưu địa chỉ số lấy data 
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
                    // Advance tile counters: inner=k, middle=n, outer=m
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

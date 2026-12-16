
`default_nettype none

module gemm_top #(
    parameter ARRAY_M     = 16,
    parameter ARRAY_N     = 16,
    parameter DATA_W      = 8,
    parameter ACC_W       = 32,
    parameter SRAM0_DEPTH = 16384,   // 16 KB (was 64 KB)
    parameter SRAM0_AW    = 14
)(
    input  wire                   clk,
    input  wire                   rst_n,

    // interfopce tb và bộ điều khiển GEMM
    input  wire                   cmd_valid,
    input  wire  [15:0]           cmd_src0,
    input  wire  [15:0]           cmd_src1,
    input  wire  [15:0]           cmd_dst,
    input  wire  [15:0]           cmd_M,
    input  wire  [15:0]           cmd_N,
    input  wire  [15:0]           cmd_K,
    input  wire  [7:0]            cmd_flags,
    input  wire  [15:0]           cmd_imm,
    input  wire                   cmd_dtype,
    output wire                   gm_busy,
    output wire                   gm_done,
    // giao tiếp giữa test bench và SRAM

    input  wire                   host_rd_en,
    input  wire  [SRAM0_AW-1:0]   host_rd_addr,
    output wire  [DATA_W-1:0]     host_rd_data,
    input  wire                   host_wr_en,
    input  wire  [SRAM0_AW-1:0]   host_wr_addr,
    input  wire  [DATA_W-1:0]     host_wr_data
);
   // giao tiếp bộ điều khiển GEMM và SRAM
    wire                  gm_rd_en;
    wire [SRAM0_AW-1:0]   gm_rd_addr;
    wire [DATA_W-1:0]     gm_rd_data;
    wire                  gm_wr_en;
    wire [SRAM0_AW-1:0]   gm_wr_addr;
    wire [DATA_W-1:0]     gm_wr_data;

    // Muxed để cấp quyền cho test bench(Host) hoặc gemm_ctrl tới SRAM0 dp
    wire                  sram0_en_a   = gm_busy ? gm_rd_en   : host_rd_en;
    wire [SRAM0_AW-1:0]   sram0_addr_a = gm_busy ? gm_rd_addr : host_rd_addr;
    wire [DATA_W-1:0]     sram0_dout_a;

    wire                  sram0_en_b   = gm_busy ? gm_wr_en   : host_wr_en;
    wire                  sram0_we_b   = gm_busy ? gm_wr_en   : host_wr_en;
    wire [SRAM0_AW-1:0]   sram0_addr_b = gm_busy ? gm_wr_addr : host_wr_addr;
    wire [DATA_W-1:0]     sram0_din_b  = gm_busy ? gm_wr_data : host_wr_data;

    assign gm_rd_data   = sram0_dout_a;
    assign host_rd_data = sram0_dout_a;

    // giao tiếp giữa gemm và accsram dual port
    wire                  acc_rd_en;
    wire [7:0]            acc_rd_addr;
    wire signed [ACC_W-1:0] acc_rd_data;
    wire                  acc_wr_en;
    wire [7:0]            acc_wr_addr;
    wire signed [ACC_W-1:0] acc_wr_data;

    // giao tiếp giữa  systolic array và gemm
    wire                               sa_clear;
    wire                               sa_en;
    wire                               sa_dtype_fp16;
    wire [ARRAY_M*DATA_W-1:0]          sa_a_col_flat;
    wire [ARRAY_N*DATA_W-1:0]          sa_b_row_flat;
    wire [ARRAY_M*16-1:0]              sa_a_col_fp16_flat;
    wire [ARRAY_N*16-1:0]              sa_b_row_fp16_flat;
    wire [ARRAY_M*ARRAY_N*ACC_W-1:0]   sa_acc_flat;
    wire                               sa_acc_valid ;

    // khởi tạo các khối module SRAM0 , ACCSRAM , SYSTOLIC ARRAY và GEMM_CTRL
    sram_dp #(
        .DEPTH  (SRAM0_DEPTH),
        .WIDTH  (DATA_W),
        .ADDR_W (SRAM0_AW)
    ) u_sram0 (
        .clk    (clk),
        .en_a   (sram0_en_a),
        .we_a   (1'b0),
        .addr_a (sram0_addr_a),
        .din_a  ({DATA_W{1'b0}}),
        .dout_a (sram0_dout_a),
        .en_b   (sram0_en_b),
        .we_b   (sram0_we_b),
        .addr_b (sram0_addr_b),
        .din_b  (sram0_din_b),
        .dout_b ()
    );

    sram_dp #(
        .DEPTH  (256),
        .WIDTH  (ACC_W),
        .ADDR_W (8)
    ) u_acc_sram (
        .clk    (clk),
        .en_a   (acc_rd_en),
        .we_a   (1'b0),
        .addr_a (acc_rd_addr),
        .din_a  ({ACC_W{1'b0}}),
        .dout_a (acc_rd_data),
        .en_b   (acc_wr_en),
        .we_b   (acc_wr_en),
        .addr_b (acc_wr_addr),
        .din_b  (acc_wr_data),
        .dout_b ()
    );

    gemm_ctrl #(
        .ARRAY_M     (ARRAY_M),
        .ARRAY_N     (ARRAY_N),
        .DATA_W      (DATA_W),
        .ACC_W       (ACC_W),
        .SRAM_ADDR_W (SRAM0_AW)
    ) u_gemm_ctrl (
        .clk                (clk),
        .rst_n              (rst_n),
        .cmd_valid          (cmd_valid),
        .cmd_src0           (cmd_src0),
        .cmd_src1           (cmd_src1),
        .cmd_dst            (cmd_dst),
        .cmd_M              (cmd_M),
        .cmd_N              (cmd_N),
        .cmd_K              (cmd_K),
        .cmd_flags          (cmd_flags),
        .cmd_imm            (cmd_imm),
        .cmd_dtype          (cmd_dtype),
        .sram_rd_en         (gm_rd_en),
        .sram_rd_addr       (gm_rd_addr),
        .sram_rd_data       (gm_rd_data),
        .sram_wr_en         (gm_wr_en),
        .sram_wr_addr       (gm_wr_addr),
        .sram_wr_data       (gm_wr_data),
        .acc_rd_en          (acc_rd_en),
        .acc_rd_addr        (acc_rd_addr),
        .acc_rd_data        (acc_rd_data),
        .acc_wr_en          (acc_wr_en),
        .acc_wr_addr        (acc_wr_addr),
        .acc_wr_data        (acc_wr_data),
        .sa_clear           (sa_clear),
        .sa_en              (sa_en),
        .dtype_fp16         (sa_dtype_fp16),
        .sa_a_col           (sa_a_col_flat),
        .sa_b_row           (sa_b_row_flat),
        .sa_a_col_fp16      (sa_a_col_fp16_flat),
        .sa_b_row_fp16      (sa_b_row_fp16_flat),
        .sa_acc             (sa_acc_flat),
        .busy               (gm_busy),
        .done               (gm_done)
    );
    systolic_array #(
        .M      (ARRAY_M),
        .N      (ARRAY_N),
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W)
    ) u_systolic (
        .clk             (clk),
        .rst_n           (rst_n),
        .clear_acc       (sa_clear),
        .en              (sa_en),
        .dtype_fp16      (sa_dtype_fp16),
        .a_col           (sa_a_col_flat),
        .b_row           (sa_b_row_flat),
        .a_col_fp16      (sa_a_col_fp16_flat),
        .b_row_fp16      (sa_b_row_fp16_flat),
        .acc_out         (sa_acc_flat),
        .acc_valid       (sa_acc_valid)
    );

endmodule

`default_nettype wire

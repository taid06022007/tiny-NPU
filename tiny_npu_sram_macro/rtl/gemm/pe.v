// =============================================================================
// Processing Element for Systolic Array (INT8 only) — Pure Verilog-2001
// Passes data east (a) and south (b) with 1-cycle delay
// =============================================================================
`default_nettype none

module pe #(
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input  wire                        clk,
    input  wire                        rst_n,
    input  wire                        clear_acc,
    input  wire                        en,
    // INT8 data from west / north
    input  wire  signed [DATA_W-1:0]   a_in,
    input  wire  signed [DATA_W-1:0]   b_in,
    // INT8 data to east / south (delayed 1 cycle)
    output reg   signed [DATA_W-1:0]   a_out,
    output reg   signed [DATA_W-1:0]   b_out,
    // Accumulated result (INT32)
    output wire  signed [ACC_W-1:0]    acc_out
);

    // INT8 pass-through shift registers
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_out <= {DATA_W{1'b0}};
            b_out <= {DATA_W{1'b0}};
        end else if (en) begin
            a_out <= a_in;
            b_out <= b_in;
        end
    end

    // INT8 MAC unit
    mac_int8 #(
        .DATA_W (DATA_W),
        .ACC_W  (ACC_W)
    ) u_mac_int8 (
        .clk       (clk),
        .rst_n     (rst_n),
        .clear_acc (clear_acc),
        .en        (en),
        .a_in      (a_in),
        .b_in      (b_in),
        .acc_out   (acc_out)
    );

endmodule

`default_nettype wire

// Khối để đẩy data từ lề trên xuống lề dưới , đồng thười đẩy data từ lề trái sang phải
`default_nettype none

module pe #(
    parameter DATA_W = 8,
    parameter ACC_W  = 32
)(
    input  wire                        clk,
    input  wire                        rst_n,
    input  wire                        clear_acc,
    input  wire                        en,
    input  wire  signed [DATA_W-1:0]   a_in,
    input  wire  signed [DATA_W-1:0]   b_in,
    output reg   signed [DATA_W-1:0]   a_out,
    output reg   signed [DATA_W-1:0]   b_out,
    // Đầu ra 32 bit
    output wire  signed [ACC_W-1:0]    acc_out
);

    // đẩy data
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_out <= {DATA_W{1'b0}};
            b_out <= {DATA_W{1'b0}};
        end else if (en) begin
            a_out <= a_in;
            b_out <= b_in;
        end
    end

    // chứa nhân MAC IN8 bên trong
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

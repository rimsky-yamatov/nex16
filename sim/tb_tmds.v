`timescale 1ns/1ps
// TMDS encoder check: decode every 10-bit word back to 8 bits, compare, and watch DC balance.
module tb_tmds;
    reg clk = 0; always #5 clk = ~clk;
    reg [7:0] d; reg de;
    wire [9:0] q;
    nex16_tmds_enc dut(.clk(clk), .d(d), .c0(1'b0), .c1(1'b0), .de(de), .q(q));

    reg [7:0] d1, d2;                    // 1-cycle pipeline delay
    reg de1, de2;
    integer errors = 0, n = 0, run = 0, maxrun = 0, i;
    reg [7:0] m, dec;

    always @(posedge clk) begin d1 <= d; de1 <= de; d2 <= d1; de2 <= de1; end


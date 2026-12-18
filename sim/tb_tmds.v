`timescale 1ns/1ps
// TMDS encoder check: decode every 10-bit word back to 8 bits, compare, and watch DC balance.
module tb_tmds;
    reg clk = 0; always #5 clk = ~clk;
    reg [7:0] d; reg de;
    wire [9:0] q;
    nex16_tmds_enc dut(.clk(clk), .d(d), .c0(1'b0), .c1(1'b0), .de(de), .q(q));


`timescale 1ns/1ps
// Runs the boot ROM, feeds a few characters on the UART, and dumps one frame as a PPM image.
module tb_video;
    localparam BITT = 100;
    reg clk = 1'b0, pclk = 1'b0, rst = 1'b1, rxd = 1'b1, prst = 1'b1;
    always #5 clk = ~clk;
    always #19.84 pclk = ~pclk;                  // 25.2 MHz
    wire [5:0] led; wire txd;
    wire hs, vs, de; wire [7:0] r, g, b;

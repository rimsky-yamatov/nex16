`timescale 1ns/1ps
// Boot ROM bench: checks banner + echo of a byte sent to the UART RX.
module tb_boot;
    localparam BITT = 100;                 // CLK_HZ/BAUD = 10 clocks * 10 ns
    reg clk = 1'b0, rst = 1'b1, rxd = 1'b1;
    always #5 clk = ~clk;
    wire [5:0] led;
    wire txd;
    reg  pclk = 1'b0; always #20 pclk = ~pclk;

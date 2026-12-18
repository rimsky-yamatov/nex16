`timescale 1ns/1ps
`ifndef ROM
`define ROM "rom_test.hex"
`endif
// ISA self-test bench. Port 0xFF write: 0xCAFE = pass, 0xE0nn = fail in test nn.
module tb_nex16;
    reg clk = 1'b0, rst = 1'b1;
    always #5 clk = ~clk;
    wire [5:0] led;
    wire uart_tx;
    reg  pclk = 1'b0; always #20 pclk = ~pclk;


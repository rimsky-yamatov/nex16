`timescale 1ns/1ps
`ifndef ROM
`define ROM "rom_test.hex"
`endif
// ISA self-test bench. Port 0xFF write: 0xCAFE = pass, 0xE0nn = fail in test nn.

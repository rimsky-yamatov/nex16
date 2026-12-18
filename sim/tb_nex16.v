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

    nex16_soc #(.ROM_FILE(`ROM), .CLK_HZ(100000), .BAUD(10000)) dut (
        .clk(clk), .rst(rst), .led(led), .uart_tx(uart_tx), .uart_rx(1'b1),
        .pclk(pclk), .prst(1'b0), .vid_hs(), .vid_vs(), .vid_de(), .vid_r(), .vid_g(), .vid_b());

    initial begin #100 rst = 1'b0; end

    always @(posedge clk)
        if (dut.bus_req && !dut.bus_ready && dut.bus_io && dut.bus_we && dut.bus_addr[15:0] == 16'h00FF) begin
            if (dut.bus_wdata == 16'hCAFE) $display("PASS  (t=%0t ns)", $time);
            else $display("FAIL  test %0d  (code %h)", dut.bus_wdata[7:0], dut.bus_wdata);
            $finish;
        end

    initial begin
        #40_000_000;
        $display("TIMEOUT  pc=%h cs=%h state=%0d", dut.u_cpu.pc, dut.u_cpu.sg[3], dut.u_cpu.state);
        $finish;
    end
endmodule

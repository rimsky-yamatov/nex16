`timescale 1ns/1ps
// Boot ROM bench: checks banner + echo of a byte sent to the UART RX.
module tb_boot;
    localparam BITT = 100;                 // CLK_HZ/BAUD = 10 clocks * 10 ns
    reg clk = 1'b0, rst = 1'b1, rxd = 1'b1;
    always #5 clk = ~clk;
    wire [5:0] led;
    wire txd;
    reg  pclk = 1'b0; always #20 pclk = ~pclk;
    nex16_soc #(.ROM_FILE("rom_boot.hex"), .CLK_HZ(100000), .BAUD(10000)) dut (
        .clk(clk), .rst(rst), .led(led), .uart_tx(txd), .uart_rx(rxd),
        .pclk(pclk), .prst(1'b0), .vid_hs(), .vid_vs(), .vid_de(), .vid_r(), .vid_g(), .vid_b());
    initial #100 rst = 1'b0;

    reg [7:0] buffer [0:63];
    integer n = 0, j;
    reg [7:0] c;
    initial forever begin
        @(negedge txd);
        #(BITT + BITT/2);
        for (j = 0; j < 8; j = j + 1) begin c = {txd, c[7:1]}; #BITT; end
        buffer[n] = c; n = n + 1;
    end

    task send(input [7:0] d);
        integer q;
        begin
            rxd = 1'b0; #BITT;
            for (q = 0; q < 8; q = q + 1) begin rxd = d[q]; #BITT; end
            rxd = 1'b1; #BITT;
        end
    endtask

    integer ok;
    initial begin
        #4_000_000;                         // screen drawn + banner done
        send("Q"); send("R"); send("S"); send("T");
        #300_000;
        ok = (n == 17) && buffer[0] == "N" && buffer[4] == "6" && buffer[11] == 8'h0D
             && buffer[13] == "Q" && buffer[14] == "R" && buffer[15] == "S" && buffer[16] == "T" && led == 6'h14;   // "T" = 0x54 -> low 6 bits 0x14
        $display("received %0d bytes, last=%c led=%h", n, buffer[n-1], led);
        if (ok) $display("PASS (boot)"); else $display("FAIL (boot)");
        $finish;
    end
endmodule

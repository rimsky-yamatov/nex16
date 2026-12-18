`timescale 1ns/1ps
// Runs the boot ROM, feeds a few characters on the UART, and dumps one frame as a PPM image.
module tb_video;
    localparam BITT = 100;
    reg clk = 1'b0, pclk = 1'b0, rst = 1'b1, rxd = 1'b1, prst = 1'b1;
    always #5 clk = ~clk;
    always #19.84 pclk = ~pclk;                  // 25.2 MHz
    wire [5:0] led; wire txd;
    wire hs, vs, de; wire [7:0] r, g, b;
    nex16_soc #(.ROM_FILE("rom_boot.hex"), .FONT_FILE("font8x16.hex"), .CLK_HZ(100000), .BAUD(10000)) dut (
        .clk(clk), .rst(rst), .led(led), .uart_tx(txd), .uart_rx(rxd),
        .pclk(pclk), .prst(prst), .vid_hs(hs), .vid_vs(vs), .vid_de(de), .vid_r(r), .vid_g(g), .vid_b(b));
    initial begin #100 rst = 1'b0; `ifdef SCROLL
        #20_000_000 prst = 1'b0; end
`else
        #4_000_000 prst = 1'b0; end
`endif   // video starts after the CPU has drawn the screen

    task send(input [7:0] d);
        integer q;
        begin
            rxd = 1'b0; #BITT;
            for (q = 0; q < 8; q = q + 1) begin rxd = d[q]; #BITT; end
            rxd = 1'b1; #(BITT * 80);     // slow typist: sim baud is far too fast for the CPU otherwise
        end
    endtask
    task send_cr;
        begin send(8'h0D); #4_000_000; end            // the scroll (LDIR of 2 x 1920 words) takes a few ms
    endtask
    initial begin
        #3_500_000;
        `ifdef SCROLL
        send("A"); send_cr; send("B"); send_cr; send("C"); send_cr; send("D"); #1_000_000;
`endif
        send("H"); send("e"); send("l"); send("l"); send("o"); send(" "); send("N"); send("e"); send("x"); send("1"); send("6"); send("!");
    end
    initial begin                                // make the (slow, 2 Hz) blinking cursor visible in the capture
        `ifdef SCROLL
        #20_500_000 dut.u_video.fcnt = 6'd16;
`else
        #4_500_000 dut.u_video.fcnt = 6'd16;
`endif
    end

    reg [23:0] fb [0:307199];
    integer x = 0, y = 0, frames = 0, i, fd;
    reg de_q = 0, vs_q = 1;
    always @(posedge pclk) begin
        if (de) begin fb[y * 640 + x] = {r, g, b}; x = x + 1; end
        if (de_q && !de) begin x = 0; y = y + 1; end
        if (vs_q && !vs) begin
            frames = frames + 1; y = 0; x = 0;
            if (frames == 1) begin
                fd = $fopen("frame.ppm", "w");
                $fwrite(fd, "P3\n640 480\n255\n");
                for (i = 0; i < 307200; i = i + 1)
                    $fwrite(fd, "%0d %0d %0d\n", fb[i][23:16], fb[i][15:8], fb[i][7:0]);
                $fclose(fd);
                $display("frame written");
                $finish;
            end
        end
        de_q = de; vs_q = vs;
    end
endmodule

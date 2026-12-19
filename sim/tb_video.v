`timescale 1ns/1ps
// Runs the boot ROM at the real 25.2 MHz system clock, feeds characters on the UART and
// dumps one complete 640x480 frame as a PPM image.   -DSCROLL exercises the console scrolling.
module tb_video;
    localparam BITT = 397;                       // 10 clocks per UART bit (CLK_HZ/BAUD = 10) at 25.2 MHz
`ifdef SCROLL
    localparam DUMP_FRAME = 7;
`else
    localparam DUMP_FRAME = 3;
`endif
    reg clk = 1'b0, rst = 1'b1, rxd = 1'b1;
    always #19.84 clk = ~clk;                    // 25.2 MHz
    wire [5:0] led; wire txd;
    wire hs, vs, de; wire [7:0] r, g, b;
    nex16_soc #(.ROM_FILE("rom_boot.hex"), .FONT_FILE("font8x16.hex"), .CLK_HZ(100000), .BAUD(10000)) dut (
        .clk(clk), .rst(rst), .led(led), .uart_tx(txd), .uart_rx(rxd),
        .vid_hs(hs), .vid_vs(vs), .vid_de(de), .vid_r(r), .vid_g(g), .vid_b(b));
    initial #100 rst = 1'b0;

    task send(input [7:0] d);
        integer q;
        begin
            rxd = 1'b0; #BITT;
            for (q = 0; q < 8; q = q + 1) begin rxd = d[q]; #BITT; end
            rxd = 1'b1; #(BITT * 80);            // slow typist so that the sim baud rate does not matter
        end
    endtask
    task send_cr;
        begin send(8'h0D); #18_000_000; end      // the scroll (LDIR of 2 x 1920 words) takes many ms
    endtask
    initial begin
        #22_000_000;                             // boot ROM has finished drawing the demo screen
`ifdef SCROLL
        send("A"); send_cr; send("B"); send_cr; send("C"); send_cr; send("D"); #1_000_000;
`endif
        send("H"); send("e"); send("l"); send("l"); send("o"); send(" ");
        send("N"); send("e"); send("x"); send("1"); send("6"); send("!");
    end
    initial begin                                // the 2 Hz blinking cursor would be invisible in the first frames
`ifdef SCROLL
        #70_000_000 dut.u_video.fcnt = 6'd16;
`else
        #25_000_000 dut.u_video.fcnt = 6'd16;
`endif
    end

    reg [23:0] fb [0:307199];
    integer x = 0, y = 0, frames = 0, i, fd;
    reg de_q = 0, vs_q = 1;
    always @(posedge clk) begin
        if (de) begin fb[y * 640 + x] = {r, g, b}; x = x + 1; end
        if (de_q && !de) begin x = 0; y = y + 1; end
        if (vs_q && !vs) begin
            frames = frames + 1; y = 0; x = 0;
            if (frames == DUMP_FRAME) begin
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

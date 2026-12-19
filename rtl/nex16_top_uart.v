// Tang Nano 9K first bring-up top level: CPU + UART + LEDs only (no PLL, no HDMI).
//   LED5      : heartbeat (~0.8 Hz). Blinking = bitstream loaded and 27 MHz clock running
//   LED0..4   : written by the boot ROM: 1 = CPU alive, 3 = screen memory initialised, 7 = banner sent
//   UART      : 115200 8N1 through the USB-C connector, prints "Nex16 ready" and echoes input
module nex16_top_uart (
    input        clk,        // 27 MHz (pin 52)
    input        btn_n,      // S1, active low = reset
    output [5:0] led_n,      // on-board LEDs, active low
    output       uart_tx,
    input        uart_rx
);
    reg [7:0] por = 8'd0;
    reg       b1 = 1'b1, b2 = 1'b1;
    always @(posedge clk) begin
        b1 <= btn_n; b2 <= b1;
        if (por != 8'hFF) por <= por + 8'd1;
    end
    wire rst = (por != 8'hFF) | ~b2;

    reg [24:0] hb = 25'd0;
    always @(posedge clk) hb <= hb + 25'd1;

    wire [5:0] led;
    nex16_soc #(.ROM_FILE("rom_boot.hex"), .FONT_FILE("font8x16.hex"), .CLK_HZ(27000000), .BAUD(115200)) u_soc (
        .clk(clk), .rst(rst), .led(led), .uart_tx(uart_tx), .uart_rx(uart_rx),
        .vid_hs(), .vid_vs(), .vid_de(), .vid_r(), .vid_g(), .vid_b()
    );
    assign led_n = ~{hb[24], led[4:0]};
endmodule

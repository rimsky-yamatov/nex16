// Tang Nano 9K top level: 27 MHz oscillator, S1 = reset, 6 LEDs, USB-UART, HDMI (DVI) text display
module nex16_top (
    input        clk,        // 27 MHz (pin 52)
    input        btn_n,      // S1, active low
    output [5:0] led_n,      // on-board LEDs, active low
    output       uart_tx,    // to BL702 USB-UART
    input        uart_rx,
    output       tmds_clk_p, tmds_clk_n,
    output [2:0] tmds_d_p,   tmds_d_n
);
    // ---- CPU reset
    reg [7:0] por = 8'd0;
    reg       b1 = 1'b1, b2 = 1'b1;
    always @(posedge clk) begin
        b1 <= btn_n; b2 <= b1;
        if (por != 8'hFF) por <= por + 8'd1;
    end
    wire rst = (por != 8'hFF) | ~b2;

    // ---- video clocks: 27 MHz -> 126 MHz (x5 serial clock) -> /5 = 25.2 MHz pixel clock
    wire fclk, pll_lock, pclk;

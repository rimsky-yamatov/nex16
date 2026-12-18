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

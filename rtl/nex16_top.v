// Tang Nano 9K top level: 27 MHz oscillator -> PLL -> one 25.2 MHz system clock that is also the
// pixel clock.  S1 = reset, 6 LEDs, USB-UART, HDMI (DVI) 80x25 text display.
module nex16_top (
    input        clk,        // 27 MHz (pin 52)
    input        btn_n,      // S1, active low
    output [5:0] led_n,      // on-board LEDs, active low
    output       uart_tx,    // to BL702 USB-UART
    input        uart_rx,
    output       tmds_clk_p, tmds_clk_n,
    output [2:0] tmds_d_p,   tmds_d_n
);
    // ---- clocks: 27 MHz -> 126 MHz (x5 serial clock) -> /5 = 25.2 MHz system / pixel clock
    wire fclk, pll_lock, sclk;
    rPLL #(
        .FCLKIN("27"), .DEVICE("GW1NR-9C"),
        .DYN_IDIV_SEL("false"), .IDIV_SEL(2),
        .DYN_FBDIV_SEL("false"), .FBDIV_SEL(13),
        .DYN_ODIV_SEL("false"), .ODIV_SEL(4),
        .PSDA_SEL("0000"), .DYN_DA_EN("false"), .DUTYDA_SEL("1000"),
        .CLKOUT_FT_DIR(1'b1), .CLKOUTP_FT_DIR(1'b1),
        .CLKOUT_DLY_STEP(0), .CLKOUTP_DLY_STEP(0),
        .CLKFB_SEL("internal"), .CLKOUT_BYPASS("false"), .CLKOUTP_BYPASS("false"),
        .CLKOUTD_BYPASS("false"), .DYN_SDIV_SEL(2), .CLKOUTD_SRC("CLKOUT"), .CLKOUTD3_SRC("CLKOUT")
    ) u_pll (
        .CLKIN(clk), .CLKFB(1'b0), .RESET(1'b0), .RESET_P(1'b0),
        .FBDSEL(6'b0), .IDSEL(6'b0), .ODSEL(6'b0), .PSDA(4'b0), .DUTYDA(4'b0), .FDLY(4'b0),
        .CLKOUT(fclk), .LOCK(pll_lock), .CLKOUTP(), .CLKOUTD(), .CLKOUTD3()
    );
    CLKDIV #(.DIV_MODE("5"), .GSREN("false")) u_div5 (
        .HCLKIN(fclk), .RESETN(pll_lock), .CALIB(1'b0), .CLKOUT(sclk)
    );

    // ---- reset (system clock domain): held while the PLL is unlocked, plus power-on delay and button S1
    reg [7:0] por = 8'd0;
    reg       b1 = 1'b1, b2 = 1'b1;
    always @(posedge sclk or negedge pll_lock)
        if (!pll_lock) begin por <= 8'd0; b1 <= 1'b1; b2 <= 1'b1; end
        else begin
            b1 <= btn_n; b2 <= b1;
            if (por != 8'hFF) por <= por + 8'd1;
        end
    wire rst = (por != 8'hFF) | ~b2;

    // ---- SoC
    wire [5:0] led;
    wire       hs, vs, de;
    wire [7:0] vr, vg, vb;
    nex16_soc #(.ROM_FILE("rom_boot.hex"), .FONT_FILE("font8x16.hex"), .CLK_HZ(25200000), .BAUD(115200)) u_soc (
        .clk(sclk), .rst(rst), .led(led), .uart_tx(uart_tx), .uart_rx(uart_rx),
        .vid_hs(hs), .vid_vs(vs), .vid_de(de), .vid_r(vr), .vid_g(vg), .vid_b(vb)
    );
    assign led_n = ~led;

    nex16_dvi_tx u_dvi (
        .pclk(sclk), .fclk(fclk), .rst(rst),
        .r(vr), .g(vg), .b(vb), .hs(hs), .vs(vs), .de(de),
        .tmds_clk_p(tmds_clk_p), .tmds_clk_n(tmds_clk_n), .tmds_d_p(tmds_d_p), .tmds_d_n(tmds_d_n)
    );
endmodule

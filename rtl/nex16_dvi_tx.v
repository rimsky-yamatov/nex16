// ============================================================================
//  DVI/HDMI transmitter for Gowin GW1NR-9 (Tang Nano 9K)
//  3 x TMDS encoder + 3 x OSER10 (10:1 DDR serializer, FCLK = 5 x PCLK) + clock channel
//  Uses Gowin primitives OSER10 / TLVDS_OBUF -> synthesis only (NOT simulated here).
// ============================================================================
module nex16_dvi_tx (
    input        pclk,        // pixel clock (25.2 MHz)
    input        fclk,        // 5 x pixel clock (126 MHz)
    input        rst,         // active high
    input  [7:0] r, g, b,
    input        hs, vs, de,  // hs/vs active low (sent as-is on channel 0)
    output       tmds_clk_p, tmds_clk_n,
    output [2:0] tmds_d_p,   tmds_d_n
);
    wire [9:0] t0, t1, t2;
    nex16_tmds_enc e0 (.clk(pclk), .d(b), .c0(hs),   .c1(vs),   .de(de), .q(t0));
    nex16_tmds_enc e1 (.clk(pclk), .d(g), .c0(1'b0), .c1(1'b0), .de(de), .q(t1));
    nex16_tmds_enc e2 (.clk(pclk), .d(r), .c0(1'b0), .c1(1'b0), .de(de), .q(t2));

    wire [3:0] ser;

// ============================================================================
//  DVI/HDMI transmitter for Gowin GW1NR-9 (Tang Nano 9K)
//  3 x TMDS encoder + 3 x OSER10 (10:1 DDR serializer, FCLK = 5 x PCLK) + clock channel
//  Uses Gowin primitives OSER10 / ELVDS_OBUF (emulated LVDS: the HDMI pins of this board have no true-LVDS support) -> synthesis only (NOT simulated here).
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
    OSER10 s0 (.Q(ser[0]), .D0(t0[0]), .D1(t0[1]), .D2(t0[2]), .D3(t0[3]), .D4(t0[4]),
               .D5(t0[5]), .D6(t0[6]), .D7(t0[7]), .D8(t0[8]), .D9(t0[9]),
               .FCLK(fclk), .PCLK(pclk), .RESET(rst));
    OSER10 s1 (.Q(ser[1]), .D0(t1[0]), .D1(t1[1]), .D2(t1[2]), .D3(t1[3]), .D4(t1[4]),
               .D5(t1[5]), .D6(t1[6]), .D7(t1[7]), .D8(t1[8]), .D9(t1[9]),
               .FCLK(fclk), .PCLK(pclk), .RESET(rst));
    OSER10 s2 (.Q(ser[2]), .D0(t2[0]), .D1(t2[1]), .D2(t2[2]), .D3(t2[3]), .D4(t2[4]),
               .D5(t2[5]), .D6(t2[6]), .D7(t2[7]), .D8(t2[8]), .D9(t2[9]),
               .FCLK(fclk), .PCLK(pclk), .RESET(rst));
    OSER10 sc (.Q(ser[3]), .D0(1'b1), .D1(1'b1), .D2(1'b1), .D3(1'b1), .D4(1'b1),
               .D5(1'b0), .D6(1'b0), .D7(1'b0), .D8(1'b0), .D9(1'b0),
               .FCLK(fclk), .PCLK(pclk), .RESET(rst));

    ELVDS_OBUF ob0 (.I(ser[0]), .O(tmds_d_p[0]), .OB(tmds_d_n[0]));
    ELVDS_OBUF ob1 (.I(ser[1]), .O(tmds_d_p[1]), .OB(tmds_d_n[1]));
    ELVDS_OBUF ob2 (.I(ser[2]), .O(tmds_d_p[2]), .OB(tmds_d_n[2]));
    ELVDS_OBUF obc (.I(ser[3]), .O(tmds_clk_p),  .OB(tmds_clk_n));
endmodule

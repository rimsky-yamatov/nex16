// ============================================================================
//  Nex16 text-mode video generator  (PC-98 style 80x25 text, 8x16 font)
//   640x480@60 Hz timing (pclk = 25.2 MHz), text area 640x400 centred (40 line
//   borders).  Attribute byte as PC-98: [7]G [6]R [5]B [4]VL [3]UL [2]RV [1]BL [0]visible
//   Pipeline (per 8-pixel cell):  addr -> VRAM -> font ROM -> shifter,
//   all sync/de outputs are delayed by 8 pclk to line up with the pixels.
// ============================================================================
module nex16_video #(parameter FONT_FILE = "font8x16.hex") (
    input             pclk,
    input             prst,                // active high, synchronous to pclk
    // VRAM read port (pclk domain, 1-cycle latency)
    output reg [10:0] v_addr,
    input      [15:0] v_char,
    input      [7:0]  v_attr,
    // cursor registers from the CPU clock domain (sampled through 2 FFs)
    input      [10:0] cur_pos_a,
    input      [1:0]  cur_ctl_a,           // [0]=enable [1]=blink
    // video out
    output            hs, vs, de,          // hs/vs are active low
    output     [7:0]  r, g, b,
    output            vblank
);
    // ------------------------------------------------------------ timing
    reg [9:0] hc, vc;
    reg       in_text;
    reg [3:0] lcnt;
    reg [10:0] rowb;
    reg [5:0] fcnt;
    wire hlast = (hc == 10'd799);
    wire vlast = (vc == 10'd524);
    wire [9:0] vc_n = vlast ? 10'd0 : vc + 10'd1;

    always @(posedge pclk) begin
        if (prst) begin
            hc <= 10'd0; vc <= 10'd0; in_text <= 1'b0; lcnt <= 4'd0; rowb <= 11'd0; fcnt <= 6'd0;
        end else begin
            hc <= hlast ? 10'd0 : hc + 10'd1;
            if (hlast) begin
                vc <= vc_n;
                if (vlast) fcnt <= fcnt + 6'd1;
                if (vc_n == 10'd40) begin in_text <= 1'b1; lcnt <= 4'd0; rowb <= 11'd0; end
                else if (vc_n == 10'd440) in_text <= 1'b0;
                else if (in_text) begin
                    lcnt <= lcnt + 4'd1;
                    if (lcnt == 4'd15) rowb <= rowb + 11'd80;
                end
            end
        end
    end

    // ------------------------------------------------ cursor CDC (slow signals)
    reg [10:0] cp1, cp2;
    reg [1:0]  cc1, cc2;
    always @(posedge pclk) begin cp1 <= cur_pos_a; cp2 <= cp1; cc1 <= cur_ctl_a; cc2 <= cc1; end

    // ------------------------------------------------------------ fetch
    wire [6:0] cell_c = hc[9:3];
    wire [2:0] ph     = hc[2:0];
    always @(posedge pclk) if (ph == 3'd0) v_addr <= rowb + {4'd0, cell_c};

    (* ram_style = "block" *) reg [7:0] font [0:4095];
    initial $readmemh(FONT_FILE, font);
    reg [7:0] f_q;
    always @(posedge pclk) f_q <= font[{v_char[7:0], lcnt}];

    wire cur_here = (v_addr == cp2) && cc2[0] && (!cc2[1] || fcnt[4]);
    wire a_vis = v_attr[0], a_blk = v_attr[1], a_rev = v_attr[2], a_ul = v_attr[3], a_vl = v_attr[4];
    reg  [7:0] bmp;
    always @* begin
        bmp = f_q;
        if (a_ul && lcnt == 4'd15) bmp = 8'hFF;
        if (a_vl) bmp[7] = 1'b1;
        if (!a_vis || (a_blk && fcnt[5])) bmp = 8'h00;
        if (a_rev ^ cur_here) bmp = ~bmp;
    end
    wire [2:0] col  = a_vis ? v_attr[7:5] : 3'b000;
    wire [2:0] colx = (col == 3'b000 && cur_here) ? 3'b111 : col;

    reg [7:0] sh;
    reg [2:0] shc;
    always @(posedge pclk) begin
        if (ph == 3'd7) begin
            sh  <= (in_text && hc < 10'd640) ? bmp : 8'h00;
            shc <= colx;
        end else sh <= {sh[6:0], 1'b0};
    end

    // ------------------------------------------------ sync / blanking (delayed 8)
    wire act  = (hc < 10'd640) && (vc < 10'd480);
    wire hs_n = ~((hc >= 10'd656) && (hc < 10'd752));
    wire vs_n = ~((vc >= 10'd490) && (vc < 10'd492));
    reg [7:0] act_d, hs_d, vs_d;
    always @(posedge pclk) begin
        act_d <= {act_d[6:0], act};
        hs_d  <= {hs_d[6:0],  hs_n};
        vs_d  <= {vs_d[6:0],  vs_n};
    end
    assign de = act_d[7];
    assign hs = hs_d[7];
    assign vs = vs_d[7];
    wire pix = sh[7];
    assign r = (de && pix && shc[1]) ? 8'hFF : 8'h00;
    assign g = (de && pix && shc[2]) ? 8'hFF : 8'h00;
    assign b = (de && pix && shc[0]) ? 8'hFF : 8'h00;
    assign vblank = (vc >= 10'd480);
endmodule

// ============================================================================
//  Text VRAM, true dual clock:  port A = CPU (clk), port B = video (pclk, read only)
//   char  : 2048 x 16 bit (low byte = ANK code, high byte reserved for kanji)
//   attr  : 2048 x  8 bit  PC-98 style  [7]=G [6]=R [5]=B [4]=VL [3]=UL [2]=RV [1]=BL [0]=visible
// ============================================================================
module nex16_vram (
    input             clk,
    input      [10:0] a,
    input      [15:0] wd,
    input             we_cl, we_ch, we_at,
    output reg [15:0] rd_c,
    output reg [7:0]  rd_a,
    input             pclk,
    input      [10:0] va,
    output reg [15:0] vq_c,
    output reg [7:0]  vq_a
);
    (* ram_style = "block" *) reg [7:0] cl [0:2047];
    (* ram_style = "block" *) reg [7:0] ch [0:2047];
    (* ram_style = "block" *) reg [7:0] at [0:2047];
`ifndef SYNTHESIS
    integer k;
    initial for (k = 0; k < 2048; k = k + 1) begin cl[k] = 8'h20; ch[k] = 8'h00; at[k] = 8'h00; end
`endif
    // port A : CPU read/write
    always @(posedge clk) begin
        if (we_cl) cl[a] <= wd[7:0];
        if (we_ch) ch[a] <= wd[15:8];
        if (we_at) at[a] <= wd[7:0];
        rd_c <= {ch[a], cl[a]};
        rd_a <= at[a];
    end
    // port B : video read
    always @(posedge pclk) begin
        vq_c <= {ch[va], cl[va]};
        vq_a <= at[va];
    end
endmodule

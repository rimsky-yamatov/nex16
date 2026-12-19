// ============================================================================
//  Text VRAM: three single-port BSRAMs shared between the CPU and the video
//  generator (so it also places with the open-source Gowin flow, which has no
//  dual-port BSRAM).  The video generator owns the port during its slot
//  (vslot = 1 for one cycle per 8-pixel cell); CPU accesses wait for it.
//   char  : 2048 x 16 bit (low byte = ANK code, high byte reserved for kanji)
//   attr  : 2048 x  8 bit  PC-98 style  [7]=G [6]=R [5]=B [4]=VL [3]=UL [2]=RV [1]=BL [0]=visible
//  Read data appears one cycle after the address (q_c / q_a).
// ============================================================================
module nex16_vram (
    input             clk,
    input             vslot,          // 1 = this cycle's address comes from the video generator
    input      [10:0] va,             // video cell address
    input      [10:0] a,              // CPU word address
    input      [15:0] wd,
    input             we_cl, we_ch, we_at,   // CPU write enables (never asserted during vslot)
    output reg [15:0] q_c,
    output reg [7:0]  q_a
);
    (* ram_style = "block" *) reg [7:0] cl [0:2047];
    (* ram_style = "block" *) reg [7:0] ch [0:2047];
    (* ram_style = "block" *) reg [7:0] at [0:2047];
`ifndef SYNTHESIS
    integer k;
    initial for (k = 0; k < 2048; k = k + 1) begin cl[k] = 8'h20; ch[k] = 8'h00; at[k] = 8'h00; end
`endif
    wire [10:0] am = vslot ? va : a;
    always @(posedge clk) begin
        if (we_cl) cl[am] <= wd[7:0];
        q_c[7:0] <= cl[am];
    end
    always @(posedge clk) begin
        if (we_ch) ch[am] <= wd[15:8];
        q_c[15:8] <= ch[am];
    end
    always @(posedge clk) begin
        if (we_at) at[am] <= wd[7:0];
        q_a <= at[am];
    end
endmodule

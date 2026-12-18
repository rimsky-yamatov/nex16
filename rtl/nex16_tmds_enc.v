// DVI/HDMI TMDS 8b/10b encoder (one channel), registered output.
module nex16_tmds_enc (
    input            clk,
    input      [7:0] d,
    input            c0, c1,      // control bits (hsync/vsync on channel 0)
    input            de,
    output reg [9:0] q
);

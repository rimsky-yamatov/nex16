// DVI/HDMI TMDS 8b/10b encoder (one channel), registered output.
module nex16_tmds_enc (
    input            clk,
    input      [7:0] d,
    input            c0, c1,      // control bits (hsync/vsync on channel 0)
    input            de,
    output reg [9:0] q
);
    wire [3:0] n1d = d[0] + d[1] + d[2] + d[3] + d[4] + d[5] + d[6] + d[7];
    wire use_xnor  = (n1d > 4'd4) || (n1d == 4'd4 && !d[0]);
    wire [8:0] qm;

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
    assign qm[0] = d[0];
    assign qm[1] = use_xnor ? ~(qm[0] ^ d[1]) : (qm[0] ^ d[1]);
    assign qm[2] = use_xnor ? ~(qm[1] ^ d[2]) : (qm[1] ^ d[2]);
    assign qm[3] = use_xnor ? ~(qm[2] ^ d[3]) : (qm[2] ^ d[3]);
    assign qm[4] = use_xnor ? ~(qm[3] ^ d[4]) : (qm[3] ^ d[4]);
    assign qm[5] = use_xnor ? ~(qm[4] ^ d[5]) : (qm[4] ^ d[5]);
    assign qm[6] = use_xnor ? ~(qm[5] ^ d[6]) : (qm[5] ^ d[6]);
    assign qm[7] = use_xnor ? ~(qm[6] ^ d[7]) : (qm[6] ^ d[7]);
    assign qm[8] = ~use_xnor;

    wire [3:0] n1q = qm[0] + qm[1] + qm[2] + qm[3] + qm[4] + qm[5] + qm[6] + qm[7];
    wire [3:0] n0q = 4'd8 - n1q;
    wire signed [5:0] dn = $signed({2'b00, n1q}) - $signed({2'b00, n0q});   // n1 - n0
    reg  signed [5:0] cnt;                                                   // running disparity

    always @(posedge clk) begin
        if (!de) begin
            cnt <= 6'sd0;
            case ({c1, c0})
                2'b00: q <= 10'b1101010100;
                2'b01: q <= 10'b0010101011;
                2'b10: q <= 10'b0101010100;
                2'b11: q <= 10'b1010101011;
            endcase
        end else if (cnt == 6'sd0 || n1q == n0q) begin
            q[9]   <= ~qm[8];
            q[8]   <= qm[8];
            q[7:0] <= qm[8] ? qm[7:0] : ~qm[7:0];
            cnt    <= qm[8] ? cnt + dn : cnt - dn;
        end else if ((cnt > 6'sd0 && n1q > n0q) || (cnt < 6'sd0 && n0q > n1q)) begin
            q[9]   <= 1'b1;
            q[8]   <= qm[8];
            q[7:0] <= ~qm[7:0];
            cnt    <= cnt + (qm[8] ? 6'sd2 : 6'sd0) - dn;
        end else begin
            q[9]   <= 1'b0;
            q[8]   <= qm[8];
            q[7:0] <= qm[7:0];
            cnt    <= cnt - (qm[8] ? 6'sd0 : 6'sd2) + dn;
        end
    end
endmodule

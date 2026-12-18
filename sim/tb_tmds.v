`timescale 1ns/1ps
// TMDS encoder check: decode every 10-bit word back to 8 bits, compare, and watch DC balance.
module tb_tmds;
    reg clk = 0; always #5 clk = ~clk;
    reg [7:0] d; reg de;
    wire [9:0] q;
    nex16_tmds_enc dut(.clk(clk), .d(d), .c0(1'b0), .c1(1'b0), .de(de), .q(q));

    reg [7:0] d1, d2;                    // 1-cycle pipeline delay
    reg de1, de2;
    integer errors = 0, n = 0, run = 0, maxrun = 0, i;
    reg [7:0] m, dec;

    always @(posedge clk) begin d1 <= d; de1 <= de; d2 <= d1; de2 <= de1; end

    always @(negedge clk) if (de1) begin
        m = q[9] ? ~q[7:0] : q[7:0];
        dec[0] = m[0];
        for (i = 1; i < 8; i = i + 1)
            dec[i] = q[8] ? (m[i] ^ m[i-1]) : ~(m[i] ^ m[i-1]);
        n = n + 1;
        if (dec !== d1) begin errors = errors + 1; if (errors < 5) $display("MISMATCH d=%h dec=%h q=%b", d1, dec, q); end
        run = run + (q[0]+q[1]+q[2]+q[3]+q[4]+q[5]+q[6]+q[7]+q[8]+q[9]) * 2 - 10;
        if (run > maxrun) maxrun = run;
        if (-run > maxrun) maxrun = -run;
    end

    integer t;
    initial begin
        de = 0; d = 0; #50;
        for (t = 0; t < 20000; t = t + 1) begin
            @(posedge clk); #1; de = 1;
            d = (t < 256) ? t[7:0] : ($random & 8'hFF);
        end
        de = 0; #100;
        $display("TMDS: %0d words, %0d decode errors, max running disparity %0d", n, errors, maxrun);
        if (errors == 0 && maxrun <= 12) $display("PASS (tmds)"); else $display("FAIL (tmds)");
        $finish;
    end
endmodule

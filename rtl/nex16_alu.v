// ============================================================================
//  Nex16 ALU  (purely combinational, area-optimised: one add/sub unit,
//  one 16-bit rotator shared by SHL/SHR/SAR/ROL/ROR)
//  func map:
//   00 MOV   01 ADD   02 ADC   03 SUB   04 SBC   05 AND   06 OR    07 XOR
//   08 CMP   09 TEST  0A SHL   0B SHR   0C SAR   0D ROL   0E ROR   0F NOT
//   10 NEG   11 MUL*  12 MULH* 13 MULHS* 14 DIV* 15 MOD* 16 SWAP  17 EXTB
//   18 ZEXTB                 (* iterative units inside the CPU, 16 cycles)
//  C flag after SUB/SBC/CMP/NEG = borrow (1 when a < b unsigned), like Z80/x86.
// ============================================================================
module nex16_alu (
    input      [5:0]  func,
    input      [15:0] a,        // destination operand
    input      [15:0] b,        // source operand
    input             cin,      // current carry flag
    output reg [15:0] y,
    output reg        c,
    output reg        v,
    output reg        wr,       // write y back to destination
    output reg        setf      // update Z/N/C/V
);
    // ---------------- shared add / subtract -------------------------------
    wire is_neg = (func == 6'h10);
    wire is_sub = (func == 6'h03) || (func == 6'h04) || (func == 6'h08) || is_neg;
    wire [15:0] ax   = is_neg ? 16'd0 : a;
    wire [15:0] bx   = is_sub ? ~b : b;
    wire        cx   = (func == 6'h02) ? cin :                   // ADC
                       (func == 6'h03 || func == 6'h08 || is_neg) ? 1'b1 :   // SUB CMP NEG
                       (func == 6'h04) ? ~cin : 1'b0;           // SBC / ADD
    wire [16:0] sum  = {1'b0, ax} + {1'b0, bx} + {16'd0, cx};
    wire        s_c  = is_sub ? ~sum[16] : sum[16];
    wire        s_v  = (ax[15] == bx[15]) && (sum[15] != ax[15]);

    // ---------------- shared rotator --------------------------------------
    wire [3:0]  n    = b[3:0];
    wire        left = (func == 6'h0A) || (func == 6'h0D);       // SHL / ROL
    wire [3:0]  rs   = left ? n : (4'd0 - n);                    // rotate-left amount
    wire [15:0] r1   = rs[0] ? {a[14:0],  a[15]}    : a;
    wire [15:0] r2   = rs[1] ? {r1[13:0], r1[15:14]} : r1;
    wire [15:0] r3   = rs[2] ? {r2[11:0], r2[15:12]} : r2;
    wire [15:0] rot  = rs[3] ? {r3[7:0],  r3[15:8]}  : r3;
    wire [15:0] mshl = 16'hFFFF << n;                            // bits kept by SHL
    wire [15:0] mshr = 16'hFFFF >> n;                            // bits kept by SHR
    wire        rc   = (n == 4'd0) ? cin : (left ? rot[0] : rot[15]);

    always @* begin
        y = 16'h0000; c = 1'b0; v = 1'b0; wr = 1'b1; setf = 1'b1;
        case (func)
            6'h00: begin y = b; setf = 1'b0; end
            6'h01, 6'h02, 6'h03, 6'h04, 6'h10: begin y = sum[15:0]; c = s_c; v = s_v; end
            6'h08: begin y = sum[15:0]; c = s_c; v = s_v; wr = 1'b0; end
            6'h05: y = a & b;
            6'h06: y = a | b;
            6'h07: y = a ^ b;
            6'h09: begin y = a & b; wr = 1'b0; end
            6'h0A: begin y = rot & mshl; c = rc; end
            6'h0B: begin y = rot & mshr; c = rc; end
            6'h0C: begin y = (rot & mshr) | (a[15] ? ~mshr : 16'd0); c = rc; end
            6'h0D: begin y = rot; c = rc; end
            6'h0E: begin y = rot; c = rc; end
            6'h0F: y = ~b;
            6'h11, 6'h12, 6'h13, 6'h14, 6'h15: begin y = 16'd0; end   // iterative unit in CPU
            6'h16: begin y = {b[7:0], b[15:8]}; setf = 1'b0; end
            6'h17: begin y = {{8{b[7]}}, b[7:0]}; setf = 1'b0; end
            6'h18: begin y = {8'd0, b[7:0]}; setf = 1'b0; end
            default: begin y = a; wr = 1'b0; setf = 1'b0; end
        endcase
    end
endmodule

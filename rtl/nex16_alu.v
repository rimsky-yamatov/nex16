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


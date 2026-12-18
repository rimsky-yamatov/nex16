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

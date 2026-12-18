// ============================================================================
//  Nex16  -  16-bit CPU core  (multi-cycle, Z80-like register machine)
//
//   R0-R7 16-bit GPR (R7 = SP by convention)     DS/ES/SS/CS 16-bit segments
//   PC 16-bit offset in CS      physical = (seg << 4) + offset  (1 MiB)
//   FLAGS: Z N C V I            reset: CS:PC = F000:0000
//   See docs/SPEC.md for the full ISA.
// ============================================================================

// ============================================================================
//  Nex16  -  16-bit CPU core  (multi-cycle, Z80-like register machine)
//
//   R0-R7 16-bit GPR (R7 = SP by convention)     DS/ES/SS/CS 16-bit segments
//   PC 16-bit offset in CS      physical = (seg << 4) + offset  (1 MiB)
//   FLAGS: Z N C V I            reset: CS:PC = F000:0000
//   See docs/SPEC.md for the full ISA.
// ============================================================================
module nex16_cpu (
    input         clk,
    input         rst,
    // system bus
    output        bus_req,
    output        bus_we,
    output        bus_io,
    output [19:0] bus_addr,
    output [15:0] bus_wdata,
    output [1:0]  bus_be,
    input  [15:0] bus_rdata,
    input         bus_ready,
    // interrupts
    input         irq,
    input  [7:0]  irq_vec,
    output        irq_ack,
    input         nmi,
    output        halted
);

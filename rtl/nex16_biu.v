// ============================================================================
//  Nex16 Bus Interface Unit
//  - turns one CPU request (byte / word / IO) into 1 or 2 bus transfers
//  - odd-address word accesses are split into two byte transfers (little endian)
//  Bus protocol (shared with SoC):
//     master holds bus_req/addr/we/be/wdata until bus_ready=1 (rdata valid then).
//     A device must act on a request only in the cycle where bus_req && !bus_ready.
// ============================================================================
module nex16_biu (
    input             clk,
    input             rst,
    // CPU side
    input             start,
    input             we,
    input             byte_op,
    input             io_op,
    input      [19:0] addr,
    input      [15:0] wdata,
    output reg        done,
    output reg [15:0] rdata,
    // system bus
    output reg        bus_req,
    output reg        bus_we,
    output reg        bus_io,
    output reg [19:0] bus_addr,
    output reg [15:0] bus_wdata,
    output reg [1:0]  bus_be,
    input      [15:0] bus_rdata,
    input             bus_ready
);
    localparam IDLE = 2'd0, A1 = 2'd1, A2 = 2'd2;
    reg [1:0]  st;
    reg        r_byte, r_unal;
    reg [19:0] r_addr;
    reg [15:0] r_wdata;
    reg [7:0]  lo;


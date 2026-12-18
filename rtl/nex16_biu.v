// ============================================================================
//  Nex16 Bus Interface Unit
//  - turns one CPU request (byte / word / IO) into 1 or 2 bus transfers
//  - odd-address word accesses are split into two byte transfers (little endian)
//  Bus protocol (shared with SoC):
//     master holds bus_req/addr/we/be/wdata until bus_ready=1 (rdata valid then).
//     A device must act on a request only in the cycle where bus_req && !bus_ready.
// ============================================================================

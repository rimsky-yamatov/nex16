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

    always @(posedge clk) begin
        if (rst) begin
            st <= IDLE; done <= 1'b0; rdata <= 16'd0;
            bus_req <= 1'b0; bus_we <= 1'b0; bus_io <= 1'b0;
            bus_addr <= 20'd0; bus_wdata <= 16'd0; bus_be <= 2'b00;
            r_byte <= 1'b0; r_unal <= 1'b0; r_addr <= 20'd0; r_wdata <= 16'd0; lo <= 8'd0;
        end else begin
            done <= 1'b0;
            case (st)
            IDLE: if (start) begin
                r_byte <= byte_op; r_addr <= addr; r_wdata <= wdata;
                r_unal <= !io_op && !byte_op && addr[0];
                bus_req <= 1'b1; bus_we <= we; bus_io <= io_op; bus_addr <= addr;
                if (io_op) begin
                    bus_be <= 2'b11; bus_wdata <= wdata;
                end else if (byte_op) begin
                    bus_be <= addr[0] ? 2'b10 : 2'b01; bus_wdata <= {wdata[7:0], wdata[7:0]};
                end else if (addr[0]) begin
                    bus_be <= 2'b10; bus_wdata <= {wdata[7:0], wdata[7:0]};
                end else begin
                    bus_be <= 2'b11; bus_wdata <= wdata;
                end
                st <= A1;
            end
            A1: if (bus_ready) begin
                if (r_unal) begin
                    lo        <= bus_rdata[15:8];
                    bus_addr  <= r_addr + 20'd1;
                    bus_be    <= 2'b01;
                    bus_wdata <= {r_wdata[15:8], r_wdata[15:8]};
                    st        <= A2;
                end else begin
                    bus_req <= 1'b0;
                    if (r_byte) rdata <= r_addr[0] ? {8'h00, bus_rdata[15:8]} : {8'h00, bus_rdata[7:0]};
                    else        rdata <= bus_rdata;
                    done <= 1'b1; st <= IDLE;
                end
            end
            A2: if (bus_ready) begin
                bus_req <= 1'b0;
                rdata   <= {bus_rdata[7:0], lo};
                done    <= 1'b1; st <= IDLE;
            end
            default: st <= IDLE;
            endcase
        end
    end
endmodule

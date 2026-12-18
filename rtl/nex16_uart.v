// Simple 8N1 UART (tx + rx).  DIV = clk cycles per bit.
module nex16_uart #(parameter DIV = 234) (
    input            clk,
    input            rst,
    input            rxd,
    output           txd,
    input            tx_start,
    input      [7:0] tx_data,
    output           tx_busy,
    output reg       rx_new,       // 1-cycle pulse
    output reg [7:0] rx_data
);
    // ---------------- TX
    reg [9:0]  tx_sh;
    reg [3:0]  tx_n;
    reg [15:0] tx_c;
    assign txd     = tx_sh[0];
    assign tx_busy = (tx_n != 4'd0);

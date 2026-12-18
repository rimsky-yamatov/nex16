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
    always @(posedge clk) begin
        if (rst) begin tx_sh <= 10'h3FF; tx_n <= 4'd0; tx_c <= 16'd0; end
        else if (tx_n == 4'd0) begin
            if (tx_start) begin tx_sh <= {1'b1, tx_data, 1'b0}; tx_n <= 4'd10; tx_c <= DIV - 1; end
        end else begin
            if (tx_c == 16'd0) begin
                tx_sh <= {1'b1, tx_sh[9:1]}; tx_n <= tx_n - 4'd1; tx_c <= DIV - 1;
            end else tx_c <= tx_c - 16'd1;
        end
    end

    // ---------------- RX
    reg        rx1, rx2;
    reg [1:0]  rs;               // 0 idle, 1 start-check, 2 data, 3 stop
    reg [15:0] rc;
    reg [2:0]  rb;
    reg [7:0]  rsh;
    always @(posedge clk) begin
        rx1 <= rxd; rx2 <= rx1;
        rx_new <= 1'b0;
        if (rst) begin rs <= 2'd0; rc <= 16'd0; rb <= 3'd0; rsh <= 8'd0; rx_data <= 8'd0; end
        else case (rs)
            2'd0: if (!rx2) begin rs <= 2'd1; rc <= (DIV >> 1); end
            2'd1: if (rc == 16'd0) begin
                      if (!rx2) begin rs <= 2'd2; rc <= DIV - 1; rb <= 3'd0; end else rs <= 2'd0;
                  end else rc <= rc - 16'd1;
            2'd2: if (rc == 16'd0) begin
                      rsh <= {rx2, rsh[7:1]}; rc <= DIV - 1;
                      if (rb == 3'd7) rs <= 2'd3; else rb <= rb + 3'd1;
                  end else rc <= rc - 16'd1;
            2'd3: if (rc == 16'd0) begin
                      if (rx2) begin rx_data <= rsh; rx_new <= 1'b1; end
                      rs <= 2'd0;
                  end else rc <= rc - 16'd1;
        endcase
    end
endmodule

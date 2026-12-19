// ============================================================================
//  Nex16 SoC  (CPU + 32 KiB RAM + 4 KiB boot ROM + text VRAM/video + UART/LED/timer)
//
//  Memory map (20-bit physical)             I/O ports (16-bit port number)
//   00000-07FFF  RAM 32 KiB (BSRAM)          0000 UART data    (R rx / W tx)
//   A0000-A0FFF  text VRAM chars (word/cell) 0001 UART status  b0=rx_valid b1=tx_busy
//   A2000-A2FFF  text VRAM attributes        0002 UART ctrl    b0=rx irq enable
//   F0000-FFFFF  boot ROM 4 KiB (mirrored)   0010 LED          b5:0
//   others       open bus (reads FFFF)       0020 TIMER reload (ms)
//                                            0021 TIMER ctrl   b0=en b1=irq-en; R b7=flag, W b7=1 clears
//  Text screen: 80x25 cells, cell n at word offset n*2 (char) / n*2 (attr).      0023 uptime ms counter (R)
//  IRQ vectors: timer = 0x20, uart rx = 0x21                                      0030 ID = 4E16
//                                                                                0040 cursor cell (0..1999)
//                                                                                0041 cursor ctl b0=en b1=blink
//                                                                                0043 video status b0=vblank
//                                                                                00FF debug port (sim monitor only)
// ============================================================================
module nex16_soc #(
    parameter ROM_FILE  = "rom_boot.hex",
    parameter FONT_FILE = "font8x16.hex",
    parameter CLK_HZ    = 27000000,
    parameter BAUD      = 115200
) (
    input        clk,
    input        rst,            // active high
    output [5:0] led,            // 1 = on
    output       uart_tx,
    input        uart_rx,
    // video (same clock: the system clock is the 25.2 MHz pixel clock in the HDMI build)
    output       vid_hs, vid_vs, vid_de,
    output [7:0] vid_r, vid_g, vid_b
);
    // ---------------------------------------------------------------- CPU
    wire        bus_req, bus_we, bus_io;
    wire [19:0] bus_addr;
    wire [15:0] bus_wdata;
    wire [1:0]  bus_be;
    reg  [15:0] bus_rdata;
    reg         bus_ready;
    wire        irq, irq_ack, halted;
    wire [7:0]  irq_vec;
    wire        vslot;                // video generator owns the VRAM port in this cycle

    nex16_cpu u_cpu (
        .clk(clk), .rst(rst),
        .bus_req(bus_req), .bus_we(bus_we), .bus_io(bus_io), .bus_addr(bus_addr),
        .bus_wdata(bus_wdata), .bus_be(bus_be), .bus_rdata(bus_rdata), .bus_ready(bus_ready),
        .irq(irq), .irq_vec(irq_vec), .irq_ack(irq_ack), .nmi(1'b0), .halted(halted)
    );

    always @(posedge clk)
        if (rst) bus_ready <= 1'b0;
        else     bus_ready <= bus_req & ~bus_ready & ~vstall;

    // VRAM is a single shared port: a CPU access that starts in the video slot waits one cycle
    wire vstall = sel_vram & vslot;
    wire acc = bus_req & ~bus_ready & ~vstall;       // single-cycle access strobe

    wire sel_ram  = ~bus_io & (bus_addr[19:15] == 5'd0);
    wire sel_rom  = ~bus_io & (bus_addr[19:16] == 4'hF);
    wire sel_vram = ~bus_io & (bus_addr[19:14] == 6'b101000);   // A0000-A3FFF
    wire v_attr_sel = bus_addr[13];                              // A2000-A3FFF = attributes

    // ---------------------------------------------------------------- RAM
    (* ram_style = "block" *) reg [7:0] ram_l [0:16383];
    (* ram_style = "block" *) reg [7:0] ram_h [0:16383];
    reg [7:0] ram_ql, ram_qh;
`ifndef SYNTHESIS
    integer k;   // simulation only: BSRAM powers up as zero on the FPGA
    initial for (k = 0; k < 16384; k = k + 1) begin ram_l[k] = 8'd0; ram_h[k] = 8'd0; end
`endif
    wire [13:0] ra = bus_addr[14:1];
    always @(posedge clk) begin
        if (acc & sel_ram & bus_we & bus_be[0]) ram_l[ra] <= bus_wdata[7:0];
        ram_ql <= ram_l[ra];
    end
    always @(posedge clk) begin
        if (acc & sel_ram & bus_we & bus_be[1]) ram_h[ra] <= bus_wdata[15:8];
        ram_qh <= ram_h[ra];
    end

    // ---------------------------------------------------------------- ROM
    (* ram_style = "block" *) reg [15:0] rom [0:2047];
    reg [15:0] rom_q;
    initial $readmemh(ROM_FILE, rom);
    always @(posedge clk) rom_q <= rom[bus_addr[11:1]];

    // --------------------------------------------------------- text VRAM
    wire        we_v = acc & sel_vram & bus_we;
    wire [15:0] vq_c;
    wire [7:0]  vq_a;
    wire [10:0] v_addr;
    nex16_vram u_vram (
        .clk(clk), .vslot(vslot), .va(v_addr), .a(bus_addr[11:1]), .wd(bus_wdata),
        .we_cl(we_v & ~v_attr_sel & bus_be[0]),
        .we_ch(we_v & ~v_attr_sel & bus_be[1]),
        .we_at(we_v &  v_attr_sel & bus_be[0]),
        .q_c(vq_c), .q_a(vq_a)
    );

    reg [10:0] cur_pos;
    reg [1:0]  cur_ctl;
    wire       vblank;

    nex16_video #(.FONT_FILE(FONT_FILE)) u_video (
        .clk(clk), .rst(rst),
        .v_addr(v_addr), .vslot(vslot), .v_char(vq_c), .v_attr(vq_a),
        .cur_pos(cur_pos), .cur_ctl(cur_ctl),
        .hs(vid_hs), .vs(vid_vs), .de(vid_de), .r(vid_r), .g(vid_g), .b(vid_b),
        .vblank(vblank)
    );

    // ------------------------------------------------------- peripherals
    wire io_acc = acc & bus_io;
    wire io_wr  = io_acc & bus_we;
    wire io_rd  = io_acc & ~bus_we;
    wire [15:0] port = bus_addr[15:0];

    // UART
    wire       tx_busy, rx_new;
    wire [7:0] rx_byte;
    reg        rx_ie;
    // 64-byte receive FIFO in one single-port BSRAM: bytes are not lost while the CPU is busy (e.g. scrolling).
    // A pending write owns the port for one cycle; otherwise the port keeps prefetching the entry at the read pointer.
    (* ram_style = "block" *) reg [7:0] rxf [0:63];
    reg  [5:0] rxf_wp, rxf_rp;
    reg  [6:0] rxf_cnt;
    reg        wr_pend, rd_cyc;
    reg  [7:0] wr_data, rxf_raw, rxf_q;
    wire       rx_valid = (rxf_cnt != 7'd0);
    wire       rx_pop   = io_rd & (port == 16'h0000) & rx_valid;
    wire [5:0] rxf_a    = wr_pend ? rxf_wp : rxf_rp;
    always @(posedge clk) begin
        if (wr_pend) rxf[rxf_a] <= wr_data;
        rxf_raw <= rxf[rxf_a];
        rd_cyc  <= ~wr_pend;
        if (rd_cyc) rxf_q <= rxf_raw;           // entry at the read pointer (refreshed every idle cycle)
    end
    nex16_uart #(.DIV(CLK_HZ / BAUD)) u_uart (
        .clk(clk), .rst(rst), .rxd(uart_rx), .txd(uart_tx),
        .tx_start(io_wr & (port == 16'h0000) & ~tx_busy), .tx_data(bus_wdata[7:0]),
        .tx_busy(tx_busy), .rx_new(rx_new), .rx_data(rx_byte)
    );

    // timer
    reg [15:0] tick_div, ms_count, tmr_reload, tmr_cnt;
    reg        tmr_en, tmr_ie, tmr_flag;
    wire       tick = (tick_div == (CLK_HZ / 1000) - 1);
    reg  [5:0] led_r;

    always @(posedge clk) begin
        if (rst) begin
            rx_ie <= 1'b0; rxf_wp <= 6'd0; rxf_rp <= 6'd0; rxf_cnt <= 7'd0; wr_pend <= 1'b0; wr_data <= 8'd0;
            tick_div <= 16'd0; ms_count <= 16'd0; tmr_reload <= 16'd0; tmr_cnt <= 16'd0;
            tmr_en <= 1'b0; tmr_ie <= 1'b0; tmr_flag <= 1'b0; led_r <= 6'd0;
            cur_pos <= 11'd0; cur_ctl <= 2'b11;
        end else begin
            wr_pend <= 1'b0;
            if (rx_new & ~rxf_cnt[6] & ~wr_pend) begin wr_pend <= 1'b1; wr_data <= rx_byte; end
            if (wr_pend) rxf_wp <= rxf_wp + 6'd1;
            if (rx_pop)  rxf_rp <= rxf_rp + 6'd1;
            case ({wr_pend, rx_pop})
                2'b10: rxf_cnt <= rxf_cnt + 7'd1;
                2'b01: rxf_cnt <= rxf_cnt - 7'd1;
                default: ;
            endcase
            if (io_wr & (port == 16'h0002)) rx_ie <= bus_wdata[0];
            if (io_wr & (port == 16'h0010)) led_r <= bus_wdata[5:0];
            if (io_wr & (port == 16'h0040)) cur_pos <= bus_wdata[10:0];
            if (io_wr & (port == 16'h0041)) cur_ctl <= bus_wdata[1:0];
            tick_div <= tick ? 16'd0 : tick_div + 16'd1;
            if (tick) begin
                ms_count <= ms_count + 16'd1;
                if (tmr_en) begin
                    if (tmr_cnt + 16'd1 >= tmr_reload) begin tmr_cnt <= 16'd0; tmr_flag <= 1'b1; end
                    else tmr_cnt <= tmr_cnt + 16'd1;
                end
            end
            if (io_wr & (port == 16'h0020)) begin tmr_reload <= bus_wdata; tmr_cnt <= 16'd0; end
            if (io_wr & (port == 16'h0021)) begin
                tmr_en <= bus_wdata[0]; tmr_ie <= bus_wdata[1];
                if (bus_wdata[7]) tmr_flag <= 1'b0;
            end
        end
    end
    assign led = led_r;

    wire tmr_irq = tmr_flag & tmr_ie;
    wire rx_irq  = rx_valid & rx_ie;
    assign irq     = tmr_irq | rx_irq;
    assign irq_vec = tmr_irq ? 8'h20 : 8'h21;

    reg [15:0] io_q;
    always @* begin
        case (port)
            16'h0000: io_q = {8'd0, rxf_q};
            16'h0001: io_q = {14'd0, tx_busy, rx_valid};
            16'h0002: io_q = {15'd0, rx_ie};
            16'h0010: io_q = {10'd0, led_r};
            16'h0020: io_q = tmr_reload;
            16'h0021: io_q = {8'd0, tmr_flag, 5'd0, tmr_ie, tmr_en};
            16'h0023: io_q = ms_count;
            16'h0030: io_q = 16'h4E16;
            16'h0040: io_q = {5'd0, cur_pos};
            16'h0041: io_q = {14'd0, cur_ctl};
            16'h0043: io_q = {15'd0, vblank};
            default:  io_q = 16'h0000;
        endcase
    end

    // -------------------------------------------------------- read mux
    always @* begin
        if (bus_io)         bus_rdata = io_q;
        else if (sel_ram)   bus_rdata = {ram_qh, ram_ql};
        else if (sel_vram)  bus_rdata = v_attr_sel ? {8'd0, vq_a} : vq_c;
        else if (sel_rom)   bus_rdata = rom_q;
        else                bus_rdata = 16'hFFFF;
    end
endmodule

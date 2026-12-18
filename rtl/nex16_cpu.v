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
    // ---------------------------------------------------------------- states
    localparam [5:0]
        S_FETCH = 6'd0,  S_WAIT  = 6'd1,  S_DEC   = 6'd2,  S_IMM   = 6'd3,
        S_ALU   = 6'd4,  S_DIV   = 6'd5,  S_MEM   = 6'd6,  S_LDD   = 6'd7,
        S_PUSH  = 6'd8,  S_POP   = 6'd9,  S_POPD  = 6'd10, S_POPR  = 6'd11,
        S_RETA  = 6'd12, S_RETF1 = 6'd13, S_RETF2 = 6'd14, S_RETI1 = 6'd15,
        S_RETI2 = 6'd16, S_RETI3 = 6'd17, S_CALLA = 6'd18, S_CALLB = 6'd19,
        S_CALLF1= 6'd20, S_CALLF2= 6'd21, S_CALLF3= 6'd22, S_CALLF4= 6'd23,
        S_JMPA  = 6'd24, S_JF1   = 6'd25, S_JF2   = 6'd26, S_INT0  = 6'd27,
        S_INT1  = 6'd28, S_INT2  = 6'd29, S_INT3  = 6'd30, S_INT4  = 6'd31,
        S_INT5  = 6'd32, S_BLK   = 6'd33, S_BLK2  = 6'd34, S_BLK3  = 6'd35,
        S_IO    = 6'd36, S_IOD   = 6'd37, S_POPF1 = 6'd38, S_HALT  = 6'd39,
        S_MUL   = 6'd40, S_BLK4  = 6'd41, S_BLK5  = 6'd42;

    // ------------------------------------------------------------- registers
    reg [15:0] r  [0:7];
    reg [15:0] sg [0:3];                 // 0=DS 1=ES 2=SS 3=CS
    reg [15:0] pc, pc_i, ir, imm, tgt, pv, rpc;
    reg [5:0]  state, ret, after_imm, pret;
    reg        fz, fn, fc, fv, fi;
    reg [7:0]  vec;
    reg        nmi_q, nmi_pend, cap_imm;
    reg [15:0] dq, dr;
    reg [4:0]  cnt;
    integer    i;
    reg        wen, sen;
    reg [2:0]  widx;
    reg [1:0]  sidx;
    reg [15:0] wval, sval;

    wire [15:0] flagw = {11'd0, fi, fv, fc, fn, fz};

    // single write port into the register file / segment file (last call in a cycle wins)
    task wr_r(input [2:0] idx, input [15:0] val);
        begin wen = 1'b1; widx = idx; wval = val; end
    endtask
    task wr_s(input [1:0] idx, input [15:0] val);
        begin sen = 1'b1; sidx = idx; sval = val; end
    endtask

    function [19:0] phys(input [15:0] s, input [15:0] o);
        phys = {s, 4'b0000} + {4'b0000, o};
    endfunction

    function cond_ok(input [3:0] cc, input z, input n, input c, input v);
        case (cc)
            4'd0:  cond_ok = 1'b1;
            4'd1:  cond_ok = z;
            4'd2:  cond_ok = ~z;
            4'd3:  cond_ok = c;
            4'd4:  cond_ok = ~c;
            4'd5:  cond_ok = n;
            4'd6:  cond_ok = ~n;
            4'd7:  cond_ok = v;
            4'd8:  cond_ok = ~v;
            4'd9:  cond_ok = (n != v);
            4'd10: cond_ok = (n == v);
            4'd11: cond_ok = ~z & (n == v);
            4'd12: cond_ok = z | (n != v);
            4'd13: cond_ok = ~c & ~z;
            4'd14: cond_ok = c | z;
            default: cond_ok = 1'b0;
        endcase
    endfunction

    // ----------------------------------------------------------------- BIU
    reg         m_start, m_we, m_byte, m_io;
    reg  [19:0] m_addr;
    reg  [15:0] ps, po;      // segment / offset fed to the single address adder
    reg         raw;         // 1 = m_addr given directly (vector fetch, I/O port)
    reg  [19:0] raddr;
    reg  [15:0] m_wdata;
    wire        biu_done;
    wire [15:0] biu_rdata;

    nex16_biu u_biu (
        .clk(clk), .rst(rst),
        .start(m_start), .we(m_we), .byte_op(m_byte), .io_op(m_io),
        .addr(m_addr), .wdata(m_wdata), .done(biu_done), .rdata(biu_rdata),
        .bus_req(bus_req), .bus_we(bus_we), .bus_io(bus_io), .bus_addr(bus_addr),
        .bus_wdata(bus_wdata), .bus_be(bus_be), .bus_rdata(bus_rdata), .bus_ready(bus_ready)
    );

    // ------------------------------------------------------------ interrupts
    wire int_take   = nmi_pend | (irq & fi);
    wire at_bound   = (state == S_FETCH) | ((state == S_BLK) & (r[1] != 16'd0));
    wire int_now    = at_bound & int_take;
    assign irq_ack  = int_now & ~nmi_pend & irq;
    assign halted   = (state == S_HALT);

    // --------------------------------------------------------------- decode
    wire [15:0] iw   = (state == S_DEC) ? biu_rdata : ir;
    wire [3:0]  maj  = iw[15:12];
    wire [2:0]  f_rd = iw[11:9];
    wire [2:0]  f_rs = iw[8:6];
    wire [5:0]  f_fn = (maj == 4'd3) ? 6'h01 : iw[5:0];
    wire [15:0] sx9  = {{7{iw[8]}}, iw[8:0]};
    wire [15:0] sx8w = {{7{iw[7]}}, iw[7:0], 1'b0};
    wire        fn_div  = (f_fn == 6'h14) || (f_fn == 6'h15);
    wire        fn_mul  = (f_fn == 6'h11) || (f_fn == 6'h12) || (f_fn == 6'h13);
    wire        fn_slow = fn_div | fn_mul;

    wire [15:0] alu_a = r[f_rd];
    wire [15:0] alu_b = (maj == 4'd1) ? imm : (maj == 4'd3) ? sx9 : r[f_rs];
    wire [15:0] alu_y;
    wire        alu_c, alu_v, alu_wr, alu_setf;

    nex16_alu u_alu (.func(f_fn), .a(alu_a), .b(alu_b), .cin(fc),
                     .y(alu_y), .c(alu_c), .v(alu_v), .wr(alu_wr), .setf(alu_setf));

    wire do_alu = ((state == S_DEC) && (maj == 4'd0 || maj == 4'd3)) || (state == S_ALU);

    // divider helpers
    wire [16:0] sh17    = {dr, dq[15]};
    wire [16:0] dsub    = sh17 - {1'b0, alu_b};
    wire [15:0] div_res = (ir[5:0] == 6'h14) ? dq : dr;

    // multiplier helpers (shift-add, 16 cycles)
    wire [16:0] msum    = {1'b0, dr} + (dq[0] ? {1'b0, alu_b} : 17'd0);
    wire [15:0] mulhs_hi = dr - (alu_a[15] ? alu_b : 16'd0) - (alu_b[15] ? alu_a : 16'd0);
    wire [15:0] mul_res = (ir[5:0] == 6'h11) ? dq : (ir[5:0] == 6'h12) ? dr : mulhs_hi;

    // memory EA
    wire [15:0] mem_ea  = (ir[0] ? 16'd0 : r[f_rs]) + (ir[1] ? imm : 16'd0);
    wire        is_st   = (ir[15:12] == 4'd5);

    // block ops
    wire        blk_fill = ir[1];
    wire [15:0] blk_step = ir[0] ? 16'd1 : 16'd2;

    // bit ops
    wire [15:0] bmask = 16'd1 << iw[3:0];

    // ------------------------------------------------- bus request (comb)
    always @* begin
        m_start = 1'b0; m_we = 1'b0; m_byte = 1'b0; m_io = 1'b0;
        m_addr = 20'd0; m_wdata = 16'd0;
        ps = 16'd0; po = 16'd0; raw = 1'b0; raddr = 20'd0;
        case (state)
            S_FETCH: if (!int_take) begin m_start = 1'b1; ps = sg[3]; po = pc; end
            S_IMM:   begin m_start = 1'b1; ps = sg[3]; po = pc; end
            S_MEM:   begin
                m_start = 1'b1; m_we = is_st; m_byte = ir[3];
                ps = sg[ir[5:4]]; po = mem_ea; m_wdata = alu_a;
            end
            S_PUSH:  begin m_start = 1'b1; m_we = 1'b1; ps = sg[2]; po = r[7] - 16'd2; m_wdata = pv; end
            S_POP:   begin m_start = 1'b1; ps = sg[2]; po = r[7]; end
            S_INT3:  begin m_start = 1'b1; raw = 1'b1; raddr = {10'd0, vec, 2'b00}; end
            S_INT4:  begin m_start = 1'b1; raw = 1'b1; raddr = {10'd0, vec, 2'b10}; end
            S_BLK:   if ((r[1] != 16'd0) && !int_take) begin
                m_start = 1'b1; m_byte = ir[0];
                if (blk_fill) begin m_we = 1'b1; ps = sg[1]; po = r[5]; m_wdata = r[0]; end
                else          begin ps = sg[0]; po = r[4]; end
            end
            S_BLK2:  begin
                m_start = 1'b1; m_we = 1'b1; m_byte = ir[0];
                ps = sg[1]; po = r[5]; m_wdata = biu_rdata;
            end
            S_IO:    begin
                m_start = 1'b1; m_io = 1'b1; m_we = ir[5];
                raw = 1'b1; raddr = {4'd0, ir[4] ? imm : r[f_rs]}; m_wdata = alu_a;
            end
            default: ;
        endcase
        m_addr = raw ? raddr : phys(ps, po);
    end

    // ------------------------------------------------------ sequencer (seq)
    always @(posedge clk) begin
        if (rst) begin
            state <= S_FETCH; ret <= S_FETCH; after_imm <= S_FETCH; pret <= S_FETCH;
            for (i = 0; i < 8; i = i + 1) r[i] <= 16'd0;
            sg[0] <= 16'd0; sg[1] <= 16'd0; sg[2] <= 16'd0; sg[3] <= 16'hF000;
            pc <= 16'd0; pc_i <= 16'd0; ir <= 16'd0; imm <= 16'd0; tgt <= 16'd0;
            pv <= 16'd0; rpc <= 16'd0; vec <= 8'd0;
            fz <= 1'b0; fn <= 1'b0; fc <= 1'b0; fv <= 1'b0; fi <= 1'b0;
            nmi_q <= 1'b0; nmi_pend <= 1'b0; cap_imm <= 1'b0;
            dq <= 16'd0; dr <= 16'd0; cnt <= 5'd0;
        end else begin
            nmi_q <= nmi;
            wen = 1'b0; widx = 3'd0; wval = 16'd0;
            sen = 1'b0; sidx = 2'd0; sval = 16'd0;

            // ALU write-back (single-cycle ops)
            if (do_alu && !fn_slow) begin
                if (alu_wr) wr_r(f_rd, alu_y);
                if (alu_setf) begin
                    fz <= (alu_y == 16'd0); fn <= alu_y[15]; fc <= alu_c; fv <= alu_v;
                end
            end

            if (int_now) begin
                vec      <= nmi_pend ? 8'd2 : irq_vec;
                rpc      <= (state == S_BLK) ? pc_i : pc;
                nmi_pend <= 1'b0;
                state    <= S_INT0;
            end else begin
            case (state)
            // ------------------------------------------------ fetch / wait
            S_FETCH: begin pc_i <= pc; pc <= pc + 16'd2; ret <= S_DEC; state <= S_WAIT; end
            S_WAIT:  if (biu_done) begin
                state <= ret; cap_imm <= 1'b0;
                if (cap_imm) imm <= biu_rdata;
            end
            S_IMM:   begin pc <= pc + 16'd2; cap_imm <= 1'b1; ret <= after_imm; state <= S_WAIT; end

            // ---------------------------------------------------- decode
            S_DEC: begin
                ir <= iw;
                case (maj)
                    4'h0: if (fn_slow) begin dq <= alu_a; dr <= 16'd0; cnt <= 5'd0; state <= fn_mul ? S_MUL : S_DIV; end
                          else state <= S_FETCH;
                    4'h1: begin after_imm <= S_ALU; state <= S_IMM; end
                    4'h2: begin wr_r(f_rd, sx9); state <= S_FETCH; end
                    4'h3: state <= S_FETCH;
                    4'h4, 4'h5: begin
                        if (iw[1]) begin after_imm <= S_MEM; state <= S_IMM; end
                        else state <= S_MEM;
                    end
                    4'h6: begin
                        if (iw[11:8] == 4'hF) begin
                            wr_r(1, r[1] - 16'd1);
                            if ((r[1] - 16'd1) != 16'd0) pc <= pc + sx8w;
                        end else if (cond_ok(iw[11:8], fz, fn, fc, fv)) pc <= pc + sx8w;
                        state <= S_FETCH;
                    end
                    4'h7: case (iw[11:8])
                        4'h0: begin after_imm <= S_JMPA; state <= S_IMM; end
                        4'h1: begin pc <= r[iw[2:0]]; state <= S_FETCH; end
                        4'h2: begin after_imm <= S_CALLA; state <= S_IMM; end
                        4'h3: begin imm <= r[iw[2:0]]; pv <= pc; pret <= S_CALLB; state <= S_PUSH; end
                        4'h4: begin pret <= S_RETA; state <= S_POP; end
                        4'h5: begin pret <= S_RETI1; state <= S_POP; end
                        4'h6: begin after_imm <= S_JF1; state <= S_IMM; end
                        4'h7: begin after_imm <= S_CALLF1; state <= S_IMM; end
                        4'h8: begin pret <= S_RETF1; state <= S_POP; end
                        4'h9: begin vec <= iw[7:0]; rpc <= pc; state <= S_INT0; end
                        4'hA: case (iw[7:0])
                            8'd1: state <= S_HALT;
                            8'd2: begin fi <= 1'b1; state <= S_FETCH; end
                            8'd3: begin fi <= 1'b0; state <= S_FETCH; end
                            default: state <= S_FETCH;
                        endcase
                        4'hB: begin
                            if (iw[0]) begin pret <= S_POPF1; state <= S_POP; end
                            else begin pv <= flagw; pret <= S_FETCH; state <= S_PUSH; end
                        end
                        4'hC: begin
                            if (iw[3]) wr_r(iw[2:0], sg[iw[5:4]]);
                            else       wr_s(iw[5:4], r[iw[2:0]]);
                            state <= S_FETCH;
                        end
                        default: begin vec <= 8'd6; rpc <= pc_i; state <= S_INT0; end
                    endcase
                    4'h8: begin
                        if (iw[8]) begin pret <= S_POPR; state <= S_POP; end
                        else begin pv <= r[f_rd]; pret <= S_FETCH; state <= S_PUSH; end
                    end
                    4'h9: begin
                        if (iw[4]) begin after_imm <= S_IO; state <= S_IMM; end
                        else state <= S_IO;
                    end
                    4'hA: begin
                        fz <= ((r[f_rd] & bmask) == 16'd0);
                        case (iw[8:7])
                            2'd1: wr_r(f_rd, r[f_rd] | bmask);
                            2'd2: wr_r(f_rd, r[f_rd] & ~bmask);
                            2'd3: wr_r(f_rd, r[f_rd] ^ bmask);
                            default: ;
                        endcase
                        state <= S_FETCH;
                    end
                    4'hD: state <= S_BLK;
                    default: begin vec <= 8'd6; rpc <= pc_i; state <= S_INT0; end
                endcase
            end

            // ------------------------------------------------- ALU / DIV
            S_ALU: if (fn_slow) begin dq <= alu_a; dr <= 16'd0; cnt <= 5'd0; state <= fn_mul ? S_MUL : S_DIV; end
                   else state <= S_FETCH;
            S_DIV: begin
                if (cnt == 5'd16) begin
                    wr_r(ir[11:9], div_res);
                    fz <= (div_res == 16'd0); fn <= div_res[15];
                    fc <= (alu_b == 16'd0);   fv <= 1'b0;
                    state <= S_FETCH;
                end else begin
                    if (!dsub[16]) begin dr <= dsub[15:0]; dq <= {dq[14:0], 1'b1}; end
                    else           begin dr <= sh17[15:0]; dq <= {dq[14:0], 1'b0}; end
                    cnt <= cnt + 5'd1;
                end
            end

            S_MUL: begin
                if (cnt == 5'd16) begin
                    wr_r(ir[11:9], mul_res);
                    fz <= (mul_res == 16'd0); fn <= mul_res[15];
                    fc <= (ir[5:0] == 6'h11) && (dr != 16'd0); fv <= 1'b0;
                    state <= S_FETCH;
                end else begin
                    dr <= msum[16:1]; dq <= {msum[0], dq[15:1]}; cnt <= cnt + 5'd1;
                end
            end

            // --------------------------------------------- load / store
            S_MEM: begin ret <= is_st ? S_FETCH : S_LDD; state <= S_WAIT; end
            S_LDD: begin
                wr_r(ir[11:9], ir[3] ? (ir[2] ? {{8{biu_rdata[7]}}, biu_rdata[7:0]} : {8'd0, biu_rdata[7:0]})
                                     : biu_rdata);
                state <= S_FETCH;
            end

            // -------------------------------------------- stack helpers
            S_PUSH: begin wr_r(7, r[7] - 16'd2); ret <= pret; state <= S_WAIT; end
            S_POP:  begin ret <= S_POPD; state <= S_WAIT; end
            S_POPD: begin wr_r(7, r[7] + 16'd2); pv <= biu_rdata; state <= pret; end
            S_POPR: begin wr_r(ir[11:9], pv); state <= S_FETCH; end
            S_POPF1: begin {fi, fv, fc, fn, fz} <= pv[4:0]; state <= S_FETCH; end

            // ------------------------------------------- jumps / calls
            S_JMPA:  begin pc <= imm; state <= S_FETCH; end
            S_CALLA: begin pv <= pc; pret <= S_CALLB; state <= S_PUSH; end
            S_CALLB: begin pc <= imm; state <= S_FETCH; end
            S_RETA:  begin pc <= pv; state <= S_FETCH; end
            S_RETF1: begin pc <= pv; pret <= S_RETF2; state <= S_POP; end
            S_RETF2: begin wr_s(3, pv); state <= S_FETCH; end
            S_RETI1: begin pc <= pv; pret <= S_RETI2; state <= S_POP; end
            S_RETI2: begin wr_s(3, pv); pret <= S_RETI3; state <= S_POP; end
            S_RETI3: begin {fi, fv, fc, fn, fz} <= pv[4:0]; state <= S_FETCH; end
            S_CALLF1: begin tgt <= imm; after_imm <= S_CALLF2; state <= S_IMM; end
            S_CALLF2: begin pv <= sg[3]; pret <= S_CALLF3; state <= S_PUSH; end
            S_CALLF3: begin pv <= pc; pret <= S_CALLF4; state <= S_PUSH; end
            S_CALLF4: begin pc <= tgt; wr_s(3, imm); state <= S_FETCH; end
            S_JF1:   begin tgt <= imm; after_imm <= S_JF2; state <= S_IMM; end
            S_JF2:   begin pc <= tgt; wr_s(3, imm); state <= S_FETCH; end

            // ------------------------------------------------ interrupt
            S_INT0: begin pv <= flagw; pret <= S_INT1; state <= S_PUSH; end
            S_INT1: begin pv <= sg[3]; pret <= S_INT2; state <= S_PUSH; end
            S_INT2: begin pv <= rpc;   pret <= S_INT3; state <= S_PUSH; end
            S_INT3: begin ret <= S_INT4; state <= S_WAIT; end
            S_INT4: begin tgt <= biu_rdata; ret <= S_INT5; state <= S_WAIT; end
            S_INT5: begin pc <= tgt; wr_s(3, biu_rdata); fi <= 1'b0; state <= S_FETCH; end

            // ------------------------------------------------ block ops
            S_BLK: begin
                if (r[1] == 16'd0) state <= S_FETCH;
                else begin ret <= blk_fill ? S_BLK3 : S_BLK2; state <= S_WAIT; end
            end
            S_BLK2: begin ret <= S_BLK3; state <= S_WAIT; end
            S_BLK3: begin
                if (!blk_fill) wr_r(4, ir[2] ? r[4] - blk_step : r[4] + blk_step);
                state <= S_BLK4;
            end
            S_BLK4: begin wr_r(5, ir[2] ? r[5] - blk_step : r[5] + blk_step); state <= S_BLK5; end
            S_BLK5: begin wr_r(1, r[1] - 16'd1); state <= S_BLK; end

            // ------------------------------------------------------ I/O
            S_IO:  begin ret <= ir[5] ? S_FETCH : S_IOD; state <= S_WAIT; end
            S_IOD: begin wr_r(ir[11:9], biu_rdata); state <= S_FETCH; end

            S_HALT: if (int_take) state <= S_FETCH;

            default: state <= S_FETCH;
            endcase
            end

            if (wen) r[widx]  <= wval;
            if (sen) sg[sidx] <= sval;
            if (nmi && !nmi_q) nmi_pend <= 1'b1;
        end
    end
endmodule

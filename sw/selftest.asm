; ============================================================================
;  Nex16 ISA self-test  (runs from boot ROM, CS=F000)
;  Reports through debug port 0xFF:  0xCAFE = PASS,  0xE0nn = FAIL in test nn
;  r6 holds the current test number.  Each section has a local fail stub
;  because conditional branches only reach +-256 bytes.
; ============================================================================
        .equ P_LED,   0x10
        .equ P_TRLD,  0x20
        .equ P_TCTL,  0x21
        .equ P_ID,    0x30
        .equ P_DBG,   0xFF

        .org 0
start:  mov  sp, 0x7000

; ---- T1 add imm ------------------------------------------------------------
        movq r6, 1
        movq r0, 5
        add  r0, 7
        cmp  r0, 12
        bne  f1
; ---- T2 sub / borrow / flags ----------------------------------------------
        movq r6, 2
        movq r0, 3
        sub  r0, 5
        bcc  f1
        bpl  f1
        cmp  r0, 0xFFFE
        bne  f1
; ---- T3 signed overflow ----------------------------------------------------
        movq r6, 3
        mov  r0, 0x7FFF
        add  r0, 1
        bvc  f1
        bpl  f1
        bcs  f1
; ---- T4 logic --------------------------------------------------------------
        movq r6, 4
        mov  r0, 0xF0F0
        and  r0, 0x0FF0
        cmp  r0, 0x00F0
        bne  f1
        or   r0, 0x0F00
        xor  r0, 0x00FF
        cmp  r0, 0x0F0F
        bne  f1
        not  r0, r0
        cmp  r0, 0xF0F0
        bne  f1
        bra  s2
f1:     jmp  fail
s2:
; ---- T5 shifts / rotates ---------------------------------------------------
        movq r6, 5
        mov  r0, 0x8001
        shl  r0, 1
        bcc  f2
        cmp  r0, 2
        bne  f2
        mov  r0, 0x8000
        sar  r0, 4
        cmp  r0, 0xF800
        bne  f2
        mov  r0, 0x8000
        shr  r0, 15
        cmp  r0, 1
        bne  f2
        mov  r0, 0x1234
        rol  r0, 4
        cmp  r0, 0x2341
        bne  f2
        ror  r0, 4
        cmp  r0, 0x1234
        bne  f2
        movq r1, 8
        shl  r0, r1            ; register count: 0x3400
        cmp  r0, 0x3400
        bne  f2
        bra  s3
f2:     jmp  fail
s3:
; ---- T6 multiply / divide --------------------------------------------------
        movq r6, 6
        mov  r0, 300
        mov  r1, 200
        mul  r0, r1
        cmp  r0, 60000
        bne  f3
        mov  r0, 0x1234
        mov  r1, 0x1000
        mulh r0, r1
        cmp  r0, 0x0123
        bne  f3
        mov  r0, 0xFFFE
        movq r1, 3
        mulhs r0, r1
        cmp  r0, 0xFFFF
        bne  f3
        mov  r0, 1000
        movq r1, 7
        div  r0, r1
        cmp  r0, 142
        bne  f3
        mov  r0, 1000
        mod  r0, r1
        cmp  r0, 6
        bne  f3
        mov  r0, 40000
        div  r0, 200           ; immediate divisor = 200
        cmp  r0, 200
        bne  f3
        mov  r0, 0x8000
        movq r1, 0
        div  r0, r1            ; divide by zero: FFFF, C=1
        bcc  f3
        cmp  r0, 0xFFFF
        bne  f3
        bra  s4
f3:     jmp  fail
s4:
; ---- T7 byte helpers -------------------------------------------------------
        movq r6, 7
        mov  r0, 0x12F4
        swap r1, r0
        cmp  r1, 0xF412
        bne  f4
        extb r1, r0
        cmp  r1, 0xFFF4
        bne  f4
        zextb r1, r0
        cmp  r1, 0x00F4
        bne  f4
        movq r2, 10
        neg  r3, r2
        cmp  r3, 0xFFF6
        bne  f4
; ---- T8 memory -------------------------------------------------------------
        movq r6, 8
        mov  r0, 0xBEEF
        st   [ds:0x200], r0
        ld   r1, [ds:0x200]
        cmp  r1, 0xBEEF
        bne  f4
        ldb  r1, [ds:0x200]
        cmp  r1, 0x00EF
        bne  f4
        ldb  r1, [ds:0x201]
        cmp  r1, 0x00BE
        bne  f4
        ldbs r1, [ds:0x200]
        cmp  r1, 0xFFEF
        bne  f4
        movq r0, 0
        st   [ds:0x300], r0
        st   [ds:0x302], r0
        mov  r0, 0x1234
        st   [ds:0x301], r0    ; unaligned write
        ld   r1, [ds:0x300]
        cmp  r1, 0x3400
        bne  f4
        ld   r1, [ds:0x302]
        cmp  r1, 0x0012
        bne  f4
        ld   r1, [ds:0x301]   ; unaligned read
        cmp  r1, 0x1234
        bne  f4
        mov  r2, 0x400
        mov  r0, 0xA5A5
        st   [ds:r2+8], r0
        ld   r1, [ds:0x408]
        cmp  r1, 0xA5A5
        bne  f4
        ld   r1, [ds:r2+8]
        cmp  r1, 0xA5A5
        bne  f4
        stb  [es:r2], r0
        ldb  r1, [ds:r2]
        cmp  r1, 0x00A5
        bne  f4
        bra  s9
f4:     jmp  fail
s9:
; ---- T9 stack / call / ret -------------------------------------------------
        movq r6, 9
        mov  r0, 0x1111
        mov  r1, 0x2222
        push r0
        push r1
        pop  r2
        pop  r3
        cmp  r2, 0x2222
        bne  f5
        cmp  r3, 0x1111
        bne  f5
        cmp  sp, 0x7000
        bne  f5
        movq r4, 0
        call sub1
        call sub1
        cmp  r4, 2
        bne  f5
        mov  r5, sub1
        call r5
        cmp  r4, 3
        bne  f5
        cmp  sp, 0x7000
        bne  f5
        mov  r5, j9
        jmp  r5
        bra  f5
j9:     jmp  j9b
        bra  f5
j9b:
; ---- T10 conditional branches ---------------------------------------------
        movq r6, 10
        mov  r0, 0xFFFF
        cmp  r0, 1             ; 65535 vs 1 : unsigned above, signed less
        bls  f5
        bge  f5
        bcs  f5
        bgt  f5
        ble  tA
        bra  f5
tA:     bhi  tB
        bra  f5
tB:     movq r0, 1
        cmp  r0, 0xFFFF        ; 1 vs 65535 : unsigned below, signed greater
        bcc  f5
        bhi  f5
        blt  f5
        ble  f5
        bls  tC
        bra  f5
tC:     bgt  tD
        bra  f5
tD:     bge  tE
        bra  f5
tE:     cmp  r0, r0
        bne  f5
        bcs  f5
        blt  f5
        bgt  f5
        bhi  f5
        beq  tF
        bra  f5
tF:     bra  s11
f5:     jmp  fail
s11:
; ---- T11 DJNZ loop ---------------------------------------------------------
        movq r6, 11
        movq r0, 0
        movq r1, 10
lp11:   addq r0, 3
        djnz lp11
        cmp  r0, 30
        bne  f6
        cmp  r1, 0
        bne  f6
; ---- T12 INT / RETI --------------------------------------------------------
        movq r6, 12
        mov  r0, isr1
        st   [ds:0x100], r0
        mov  r0, 0xF000
        st   [ds:0x102], r0
        movq r4, 0
        mov  r5, 0x5555
        cmp  r5, r5            ; Z=1 C=0 must survive the interrupt
        int  0x40
        bne  f6
        bcs  f6
        cmp  r4, 0x77
        bne  f6
        cmp  r5, 0x5555
        bne  f6
        cmp  sp, 0x7000
        bne  f6
; ---- T13 far call / far jump / segments -----------------------------------
        movq r6, 13
        movq r4, 0
        callf 0xF000, farsub
        cmp  r4, 0x33
        bne  f6
        cmp  sp, 0x7000
        bne  f6
        jmpf 0xF000, jf1
        bra  f6
jf1:    mov  r0, 0x0100
        wseg es, r0            ; ES = 0x0100 -> physical 0x1000
        mov  r1, 0x7E7E
        st   [es:0x0010], r1
        ld   r2, [ds:0x1010]
        cmp  r2, 0x7E7E
        bne  f6
        movq r3, 0
        wseg es, r3
        rseg r2, cs
        cmp  r2, 0xF000
        bne  f6
        bra  s14
f6:     jmp  fail
s14:
; ---- T14 block operations --------------------------------------------------
        movq r6, 14
        mov  r0, 0xABCD
        mov  r5, 0x500
        movq r1, 8
        fill
        cmp  r1, 0
        bne  f7
        cmp  r5, 0x510
        bne  f7
        mov  r4, 0x500
        mov  r5, 0x600
        movq r1, 8
        ldir
        ld   r2, [ds:0x600]
        cmp  r2, 0xABCD
        bne  f7
        ld   r2, [ds:0x60E]
        cmp  r2, 0xABCD
        bne  f7
        ld   r2, [ds:0x610]
        cmp  r2, 0
        bne  f7
        cmp  r4, 0x510
        bne  f7
        mov  r0, 0x1111
        st   [ds:0x700], r0
        mov  r0, 0x2222
        st   [ds:0x70E], r0
        mov  r4, 0x70E
        mov  r5, 0x80E
        movq r1, 8
        lddr
        ld   r2, [ds:0x800]
        cmp  r2, 0x1111
        bne  f7
        ld   r2, [ds:0x80E]
        cmp  r2, 0x2222
        bne  f7
        movq r0, 0x5A
        mov  r5, 0x900
        movq r1, 3
        fillb
        ld   r2, [ds:0x902]
        cmp  r2, 0x005A
        bne  f7
        mov  r4, 0x900
        mov  r5, 0xA01         ; unaligned byte copy
        movq r1, 3
        ldirb
        ld   r2, [ds:0xA02]
        cmp  r2, 0x5A5A
        bne  f7
; ---- T15 I/O and bit ops ---------------------------------------------------
        movq r6, 15
        movq r0, 0x15
        out  [P_LED], r0
        in   r1, [P_LED]
        cmp  r1, 0x15
        bne  f7
        in   r1, [P_ID]
        cmp  r1, 0x4E16
        bne  f7
        mov  r2, P_LED
        movq r0, 0x2A
        out  [r2], r0
        in   r1, [r2]
        cmp  r1, 0x2A
        bne  f7
        movq r0, 0
        bset r0, 3
        bset r0, 15
        bclr r0, 3
        bchg r0, 0
        cmp  r0, 0x8001
        bne  f7
        btst r0, 0
        beq  f7
        btst r0, 1
        bne  f7
        bra  s16
f7:     jmp  fail
s16:
; ---- T16 timer interrupt + HLT wake-up -------------------------------------
        movq r6, 16
        mov  r0, isr_t
        st   [ds:0x80], r0
        mov  r0, 0xF000
        st   [ds:0x82], r0
        movq r4, 0
        movq r0, 2
        out  [P_TRLD], r0
        movq r0, 3
        out  [P_TCTL], r0
        ei
w16:    hlt
        cmp  r4, 3
        blt  w16
        di
        movq r0, 0
        out  [P_TCTL], r0
        cmp  sp, 0x7000
        bne  fail
; ---- T17 illegal opcode trap ----------------------------------------------
        movq r6, 17
        mov  r0, isr6
        st   [ds:0x18], r0
        mov  r0, 0xF000
        st   [ds:0x1A], r0
        movq r4, 0
        .word 0xF000
        cmp  r4, 0x66
        bne  fail
        cmp  sp, 0x7000
        bne  fail

; ---- done ------------------------------------------------------------------
        mov  r0, 0xCAFE
        out  [P_DBG], r0
done:   hlt
        bra  done

fail:   mov  r0, 0xE000
        or   r0, r6
        out  [P_DBG], r0
fhalt:  hlt
        bra  fhalt

; ---- subroutines / handlers ------------------------------------------------
sub1:   addq r4, 1
        ret
farsub: movq r4, 0x33
        retf
isr1:   movq r4, 0x77
        movq r3, 1
        cmp  r3, 2             ; trash flags; RETI must restore them
        reti
isr_t:  addq r4, 1
        movq r3, 0x83          ; keep enabled, clear flag
        out  [P_TCTL], r3
        reti
isr6:   ld   r3, [ss:r7]       ; skip the illegal instruction
        addq r3, 2
        st   [ss:r7], r3
        movq r4, 0x66
        reti

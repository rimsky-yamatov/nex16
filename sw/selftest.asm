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

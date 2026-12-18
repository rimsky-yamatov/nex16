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

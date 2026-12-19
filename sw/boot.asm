; ============================================================================
;  Nex16 boot ROM
;   - draws a PC-98 style text demo on the 80x25 screen (VRAM at A000:0000 / A000:2000)
;   - UART console: received characters are echoed to the UART and to the screen
;     (CR = newline, BS = backspace, scrolls with LDIR), hardware cursor follows
;   DS = ES = A000 while the console runs.  r6 = cursor cell (0..1999).
; ============================================================================
        .equ P_UDATA,  0x00
        .equ P_USTAT,  0x01
        .equ P_LED,    0x10
        .equ P_CURPOS, 0x40
        .equ AOFF,     0x2000            ; attribute plane offset inside A000

        .org 0
start:  mov  sp, 0x7000
        movq r0, 1                       ; LED0 on: CPU is running
        out  [P_LED], r0
        mov  r0, 0xA000
        wseg es, r0
        wseg ds, r0
        clr  r5                          ; clear characters
        mov  r1, 2000
        mov  r0, 0x0020
        fill
        mov  r5, AOFF                    ; default attribute: white, visible
        mov  r1, 2000
        mov  r0, 0x00E1
        fill

        mov  r2, s_title
        mov  r5, 1*160+4
        mov  r3, 0x00C1                  ; yellow
        call vputs
        mov  r2, s_sub
        mov  r5, 2*160+4
        mov  r3, 0x00E1
        call vputs

        mov  r2, s_c1
        mov  r5, 4*160+4
        mov  r3, 0x0021                  ; blue
        call vputs
        mov  r2, s_c2
        mov  r5, 5*160+4
        mov  r3, 0x0041                  ; red
        call vputs
        mov  r2, s_c3
        mov  r5, 6*160+4
        mov  r3, 0x0061                  ; magenta
        call vputs
        mov  r2, s_c4
        mov  r5, 7*160+4
        mov  r3, 0x0081                  ; green
        call vputs
        mov  r2, s_c5
        mov  r5, 8*160+4
        mov  r3, 0x00A1                  ; cyan
        call vputs
        mov  r2, s_c6
        mov  r5, 9*160+4
        mov  r3, 0x00C1                  ; yellow
        call vputs
        mov  r2, s_c7
        mov  r5, 10*160+4
        mov  r3, 0x00E1                  ; white
        call vputs

        mov  r2, s_rev
        mov  r5, 12*160+4
        mov  r3, 0x00E5                  ; reverse
        call vputs
        mov  r2, s_ul
        mov  r5, 13*160+4
        mov  r3, 0x00E9                  ; underline
        call vputs
        mov  r2, s_bl
        mov  r5, 14*160+4
        mov  r3, 0x00E3                  ; blink
        call vputs
        mov  r2, s_vl
        mov  r5, 15*160+4
        mov  r3, 0x00F1                  ; vertical line
        call vputs

        mov  r5, 17*160+4                ; ASCII chart 0x20..0x7E
        mov  r0, 0x20
chart:  st   [es:r5], r0
        addq r5, 2
        addq r0, 1
        cmp  r0, 0x7F
        bne  chart

        mov  r2, s_prompt
        mov  r5, 21*160+4
        mov  r3, 0x00A1
        call vputs
        mov  r6, 22*80+4                 ; typing starts on row 22
        out  [P_CURPOS], r6

        movq r0, 3                       ; LED0-1 on: screen memory initialised
        out  [P_LED], r0
        mov  r2, s_uart                  ; banner on the serial port too
uloop:  ldb  r0, [cs:r2]
        cmp  r0, 0
        beq  ready
        call putc
        addq r2, 1
        bra  uloop
ready:  movq r0, 7                       ; LED0-2 on: boot finished, waiting for input
        out  [P_LED], r0

echo:   in   r1, [P_USTAT]
        btst r1, 0
        beq  echo                        ; nothing received
        in   r0, [P_UDATA]
        call putc                        ; echo to serial
        call conout                      ; and to the screen
        out  [P_LED], r0
        bra  echo

; ---- putc: r0 -> UART ------------------------------------------------------
putc:   in   r1, [P_USTAT]
        btst r1, 1                       ; tx busy?
        bne  putc
        out  [P_UDATA], r0
        ret

; ---- vputs: string at CS:r2 -> screen cell offset r5 (bytes), attr r3 ------
vputs:  ldb  r0, [cs:r2]
        cmp  r0, 0
        beq  vp_end
        st   [es:r5], r0
        mov  r4, r5
        add  r4, AOFF
        st   [es:r4], r3
        addq r2, 1
        addq r5, 2
        bra  vputs
vp_end: ret

; ---- conout: character r0 -> console (preserves r0) ------------------------
conout: push r0
        cmp  r0, 0x0D
        beq  co_cr
        cmp  r0, 0x08
        beq  co_bs
        cmp  r0, 0x20
        bcs  co_end                      ; other control codes ignored
        mov  r4, r6
        shl  r4, 1
        st   [es:r4], r0
        addq r6, 1
        bra  co_chk
co_cr:  mov  r4, r6                      ; r6 = (r6 / 80 + 1) * 80
        div  r4, 80
        addq r4, 1
        mul  r4, 80
        mov  r6, r4
        bra  co_chk
co_bs:  cmp  r6, 0
        beq  co_end
        dec  r6
        mov  r4, r6
        shl  r4, 1
        mov  r3, 0x20
        st   [es:r4], r3
co_chk: cmp  r6, 2000
        blt  co_upd
        mov  r4, 160                     ; scroll up one row (DS=ES=A000)
        clr  r5
        mov  r1, 1920
        ldir
        mov  r4, AOFF+160                ; attributes scroll too
        mov  r5, AOFF
        mov  r1, 1920
        ldir
        mov  r5, 3840                    ; blank the last row (chars + attributes)
        mov  r1, 80
        mov  r0, 0x20
        fill
        mov  r5, AOFF+3840
        mov  r1, 80
        mov  r0, 0xE1
        fill
        mov  r6, 1920
co_upd: out  [P_CURPOS], r6
co_end: pop  r0
        ret

; ---- strings ---------------------------------------------------------------
s_title:  .asciz "Nex16  16-bit CPU  -  PC-98 style text console"
          .align 2
s_sub:    .asciz "80x25 text, 8x16 font, 8 colours, HDMI 640x480"
          .align 2
s_c1:     .asciz "Colour 1 : BLUE"
          .align 2
s_c2:     .asciz "Colour 2 : RED"
          .align 2
s_c3:     .asciz "Colour 3 : MAGENTA"
          .align 2
s_c4:     .asciz "Colour 4 : GREEN"
          .align 2
s_c5:     .asciz "Colour 5 : CYAN"
          .align 2
s_c6:     .asciz "Colour 6 : YELLOW"
          .align 2
s_c7:     .asciz "Colour 7 : WHITE"
          .align 2
s_rev:    .asciz "Reverse video"
          .align 2
s_ul:     .asciz "Underline"
          .align 2
s_bl:     .asciz "Blinking"
          .align 2
s_vl:     .asciz "Vertical line"
          .align 2
s_prompt: .asciz "UART console (type on the serial port):"
          .align 2
s_uart:   .asciz "Nex16 ready\r\n"

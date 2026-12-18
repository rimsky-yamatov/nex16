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

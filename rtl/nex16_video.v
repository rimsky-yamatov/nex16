// ============================================================================
//  Nex16 text-mode video generator  (PC-98 style 80x25 text, 8x16 font)
//   640x480@60 Hz timing (pclk = 25.2 MHz), text area 640x400 centred (40 line
//   borders).  Attribute byte as PC-98: [7]G [6]R [5]B [4]VL [3]UL [2]RV [1]BL [0]visible
//   Pipeline (per 8-pixel cell):  addr -> VRAM -> font ROM -> shifter,
//   all sync/de outputs are delayed by 8 pclk to line up with the pixels.
// ============================================================================

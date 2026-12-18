// ============================================================================
//  Text VRAM, true dual clock:  port A = CPU (clk), port B = video (pclk, read only)
//   char  : 2048 x 16 bit (low byte = ANK code, high byte reserved for kanji)
//   attr  : 2048 x  8 bit  PC-98 style  [7]=G [6]=R [5]=B [4]=VL [3]=UL [2]=RV [1]=BL [0]=visible
// ============================================================================

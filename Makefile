# Nex16 build (no Python needed).
# Tools: gcc, iverilog, yosys, graphviz(dot), librsvg2-bin(rsvg-convert), imagemagick(convert)
# Optional for FPGA: nextpnr-himbaechel, gowin_pack, openFPGALoader
SIMRTL = rtl/nex16_alu.v rtl/nex16_biu.v rtl/nex16_cpu.v rtl/nex16_uart.v rtl/nex16_vram.v rtl/nex16_video.v rtl/nex16_soc.v
ALLRTL = $(SIMRTL) rtl/nex16_tmds_enc.v rtl/nex16_dvi_tx.v rtl/nex16_top.v
ASM    = build/nex16asm

.PHONY: all test video synth pnr flash schematics clean
all: test

$(ASM): tools/nex16asm.c
	@mkdir -p build
	gcc -O2 -Wall -o $@ $<
build/psf2hex: tools/psf2hex.c
	@mkdir -p build
	gcc -O2 -Wall -o $@ $<

build/rom_test.hex: sw/selftest.asm $(ASM)
	$(ASM) $< -o $@
build/rom_boot.hex: sw/boot.asm $(ASM)
	$(ASM) $< -o $@
# font8x16.hex is checked in (sw/).  Re-generate from a console font with:
#   gunzip -c /usr/share/consolefonts/Lat15-Fixed16.psf.gz > build/font.psf && build/psf2hex build/font.psf sw/font8x16.hex
build/font8x16.hex: sw/font8x16.hex
	@mkdir -p build && cp $< $@


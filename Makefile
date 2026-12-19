# Nex16 build (no Python needed).
# Tools: gcc, iverilog, yosys, graphviz(dot), librsvg2-bin(rsvg-convert), imagemagick(convert)
# Optional for FPGA: nextpnr-himbaechel, gowin_pack, openFPGALoader
SIMRTL = rtl/nex16_alu.v rtl/nex16_biu.v rtl/nex16_cpu.v rtl/nex16_uart.v rtl/nex16_vram.v rtl/nex16_video.v rtl/nex16_soc.v
ALLRTL = $(SIMRTL) rtl/nex16_tmds_enc.v rtl/nex16_dvi_tx.v rtl/nex16_top.v
ASM    = build/nex16asm

.PHONY: all test video synth pnr flash synth-uart pnr-uart flash-uart schematics clean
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

test: build/rom_test.hex build/rom_boot.hex build/font8x16.hex
	iverilog -g2005 -o build/tb_nex16 $(SIMRTL) sim/tb_nex16.v
	iverilog -g2005 -o build/tb_boot  $(SIMRTL) sim/tb_boot.v
	iverilog -g2005 -o build/tb_tmds  rtl/nex16_tmds_enc.v sim/tb_tmds.v
	cd build && vvp tb_nex16 | grep -E "PASS|FAIL|TIMEOUT"
	cd build && vvp tb_boot  | grep -E "PASS|FAIL"
	cd build && vvp tb_tmds  | grep -E "PASS|FAIL"
	$(MAKE) video

# renders one frame of the text screen (boot ROM demo) -> build/frame.png  (~20 s)
video: build/rom_boot.hex build/font8x16.hex
	iverilog -g2005 -o build/tb_video $(SIMRTL) sim/tb_video.v
	cd build && vvp tb_video | grep "frame written" && convert frame.ppm frame.png && echo "build/frame.png written"

# ---- FPGA (Tang Nano 9K, GW1NR-9) -----------------------------------------
synth: build/rom_boot.hex build/font8x16.hex
	cd build && yosys -p "read_verilog $(addprefix ../,$(ALLRTL)); \
	  hierarchy -top nex16_top; synth_gowin -top nex16_top -json nex16.json; stat" | tail -30

pnr: synth
	cd build && nextpnr-himbaechel --json nex16.json --write nex16_pnr.json \
	  --device GW1NR-LV9QN88PC6/I5 --vopt family=GW1N-9C --vopt cst=../constraints/tangnano9k.cst --freq 25.2
	cd build && gowin_pack -d GW1N-9C -o nex16.fs nex16_pnr.json

flash: pnr
	openFPGALoader -b tangnano9k build/nex16.fs

# ---- first bring-up: UART + LEDs only (no PLL/HDMI), constraints/tangnano9k_uart.cst ----
UARTRTL = $(SIMRTL) rtl/nex16_top_uart.v
synth-uart: build/rom_boot.hex build/font8x16.hex
	cd build && yosys -p "read_verilog $(addprefix ../,$(UARTRTL)); \
	  hierarchy -top nex16_top_uart; synth_gowin -top nex16_top_uart -json nex16_uart.json; stat" | tail -30

pnr-uart: synth-uart
	cd build && nextpnr-himbaechel --json nex16_uart.json --write nex16_uart_pnr.json \
	  --device GW1NR-LV9QN88PC6/I5 --vopt family=GW1N-9C --vopt cst=../constraints/tangnano9k_uart.cst --freq 27
	cd build && gowin_pack -d GW1N-9C -o nex16_uart.fs nex16_uart_pnr.json

flash-uart: pnr-uart
	openFPGALoader -b tangnano9k build/nex16_uart.fs

# ---- schematic sheet: SVG -> PNG ---------------------------------------------
schematics:
	rsvg-convert docs/schematic.svg -o docs/schematic.png

clean:
	rm -rf build

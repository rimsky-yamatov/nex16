# Nex16 仕様書 (v1.0)

16bit CPU「Nex16」と、Tang Nano 9K (GW1NR-9) 向け参照SoC。Verilog-2005のみ。Z80のような汎用レジスタ型で、8086/PC-98と同じ「セグメント:オフセット・1MiB空間・INT割り込み」を持つ。

## 1. 検証状況（正直に）

| 項目 | 状況 |
|---|---|
| ISAセルフテスト（`sw/selftest.asm`, 17項目） | iverilogで PASS。期待値をわざと壊すと FAIL することを確認済み |
| ブートROM＋UART送受信 | iverilogで PASS（バナー出力・エコー・LED） |
| 合成・配置配線（yosys + nextpnr + gowin_pack） | HDMI込みの本体とUART専用版の両方で、ビットストリーム生成まで成功。本体: LUT4 5815/8640(67%)、FF833、BSRAM 24/26、rPLL1。25.2MHzの目標に対し最大約33MHz。UART専用: LUT4 約61%、BSRAM 22/26、27MHzの目標に対し最大約33MHz（`prebuilt/*.fs`）。実機は未確認 |
| テキスト表示（80x25, 640x480@60） | シミュレーションでフレームを撮影して確認（`docs/screenshots/text_display_sim.png`）。色・反転・下線・点滅・縦線・カーソル・UART入力のエコー・全画面スクロール（文字面＋属性面）を確認 |
| TMDSエンコーダ | 2万ワードを復号して一致、DCバランス範囲内（`sim/tb_tmds.v`） |
| HDMI実出力（PLL・OSER10・ピン極性） | **未確認**（シミュレーション不可・実機なし）。PLL係数、ピンのP/N極性は基板回路図で要確認。差動出力は疑似LVDS（ELVDS_OBUF） |
| 配置配線・実機 | **未実施**（この環境にnextpnrが無い）。クロック周波数は未測定。27MHzなら余裕のはずだが要確認 |
| ピン配置 | `constraints/tangnano9k.cst`。ボード版数の回路図で要確認 |

## 2. レジスタ

| 名前 | 幅 | 説明 |
|---|---|---|
| R0-R7 | 16 | 汎用。R7=SP（PUSH/POP/CALL/RET/INTが使用）。R1=DJNZ/ブロック命令のカウンタ、R4=転送元、R5=転送先、R0=FILL値 |
| PC | 16 | CS内のオフセット（命令は常に2バイト境界） |
| DS ES SS CS | 16 | セグメント。物理アドレス = (seg<<4) + offset（20bit、1MiB、超過は切り捨て） |
| FLAGS | 5 | Z N C V I |

リセット: CS=F000, PC=0000, DS=ES=SS=0, 全レジスタ0, I=0。→ 物理 F0000 から実行。
**C は SUB/SBC/CMP/NEG ではボロー**（a<b 符号なしで1）。

## 3. 命令セット

命令は16bit語。必要なら直後に即値語が続く。メモリはリトルエンディアン、ワードの奇数アドレスアクセスも可（内部で2回に分割）。

| bit15:12 | 内容 |
|---|---|
| 0 | ALU reg,reg : `[11:9]=rd [8:6]=rs [5:0]=func` |
| 1 | ALU reg,imm16 : 即値語が続く |
| 2 / 3 | MOVQ / ADDQ rd, simm9 (-256..255) |
| 4 / 5 | LD / ST : `[11:9]=reg [8:6]=base [5:4]=seg(0DS 1ES 2SS 3CS) [3]=byte [2]=符号拡張 [1]=disp16あり [0]=baseなし` |
| 6 | Bcc : `[11:8]=cond [7:0]=simm8(語単位)`。cond=15は DJNZ(R1) |
| 7 | 制御（下表） |
| 8 | PUSH rd / POP rd（bit8=1でPOP） |
| 9 | IN / OUT : `[11:9]=reg [8:6]=portreg [5]=OUT [4]=port即値` |
| A | BTST/BSET/BCLR/BCHG rd,n (`[8:7]`=0..3) |
| D | ブロック: `[1:0]`=0 LDIR(word) 1 LDIRB 2 FILL 3 FILLB、`[2]`=1で逆方向(LDDR) |
| その他 | 不正命令 → INT 6 |

**ALU func**: 00 MOV, 01 ADD, 02 ADC, 03 SUB, 04 SBC, 05 AND, 06 OR, 07 XOR, 08 CMP, 09 TEST, 0A SHL, 0B SHR, 0C SAR, 0D ROL, 0E ROR, 0F NOT, 10 NEG, 11 MUL(下位), 12 MULH(符号なし上位), 13 MULHS(符号付き上位), 14 DIV, 15 MOD, 16 SWAP, 17 EXTB, 18 ZEXTB。
MOV/SWAP/EXTB/ZEXTB はフラグ不変。MUL/DIV/MOD は16サイクルの逐次演算。0除算は商FFFF・剰余=被除数・C=1（例外なし）。

**cond**: 0 AL, 1 EQ, 2 NE, 3 CS(below), 4 CC, 5 MI, 6 PL, 7 VS, 8 VC, 9 LT, 10 GE, 11 GT, 12 LE, 13 HI, 14 LS。分岐範囲は ±256バイト（遠くは `jmp`）。

**制御 (bit15:12=7, `[11:8]`)**: 0 JMP abs, 1 JMP reg, 2 CALL abs, 3 CALL reg, 4 RET, 5 RETI, 6 JMPF off,seg, 7 CALLF off,seg, 8 RETF, 9 INT n, A NOP/HLT/EI/DI (`[7:0]`=0/1/2/3), B PUSHF/POPF, C セグメントレジスタ移動 (WSEG/RSEG)。

## 4. 割り込み

ベクタテーブルは物理0番地、256本×4バイト（オフセット,セグメント）。INT/IRQ/NMI/不正命令で FLAGS→CS→PC をスタックに積み、I=0、`[0:vec*4]`へ分岐。RETIで復帰。
ベクタ: 2=NMI、6=不正命令、0x20=タイマ、0x21=UART受信、INT n は任意。割り込みは命令境界と、ブロック命令の1要素ごとに受け付ける（途中で割り込まれたブロック命令はレジスタの進捗を保ったまま再開）。HLTはIRQ/NMIで復帰。

## 5. バス（CPU↔SoC）

`bus_req/we/io/addr[19:0]/wdata/be[1:0]` → `bus_rdata/bus_ready`。マスタは ready まで保持。デバイスは `req && !ready` の1サイクルだけ動作する。ワード幅バス、IOは `bus_io=1` で16bitポート番号。BSRAMなら1アクセス2クロック。PSRAMなど低速デバイスも ready を遅らせるだけで接続可能。

## 6. 参照SoC (`nex16_soc.v`)

| 物理アドレス | 内容 |
|---|---|
| 00000-07FFF | RAM 32KiB (BSRAM) |
| A0000-A0FFF | テキストVRAM 文字（1セル=1ワード、下位バイト=ANKコード） |
| A2000-A2FFF | テキストVRAM 属性（1セル=1ワード、下位バイトのみ有効） |
| F0000-FFFFF | ブートROM 4KiB（ミラー） |
| 他 | オープンバス (FFFF) |

| I/Oポート | 内容 |
|---|---|
| 0000 | UART データ（R=受信FIFO(64バイト)から1バイト取り出し、W=送信） |
| 0001 | UART 状態 b0=受信FIFOに1バイト以上 b1=送信中 |
| 0002 | UART 制御 b0=受信IRQ許可 |
| 0010 | LED b5:0 (1=点灯) |
| 0020 / 0021 | タイマ 周期(ms) / 制御 b0=動作 b1=IRQ許可、R:b7=フラグ、W:b7=1でクリア |
| 0023 | 起動からのms (R) |
| 0030 | ID = 4E16 |
| 0040 / 0041 | カーソル位置(セル番号0-1999) / 制御 b0=表示 b1=点滅 |
| 0043 | 映像状態 b0=垂直ブランキング |
| 00FF | シミュレーション用デバッグポート |

UARTは115200bps 8N1。クロックは27MHz直結。

## 7. ツール

- `tools/nex16asm.c` : Cで書いたアセンブラ（Python不要）。`nex16asm in.asm -o rom.hex [-s]`。構文: `label:`、`mov r1, 5`、`ld r1,[ds:r2+8]`、`st [es:0x100], r0`、`bne label`、`callf seg, off`、`.org .word .byte .asciz .equ .align .space`。
- `make test` : アセンブル→シミュレーション。`make synth` / `make pnr` / `make flash` : 合成・配置配線・書き込み（nextpnr-himbaechel, gowin_pack, openFPGALoader が必要）。
- ROM差し替え: `build/rom_boot.hex` を作り直して再合成（`$readmemh`でBSRAM初期化）。

## 8. 性能の目安（概算・未計測）

レジスタ間演算で約6クロック、メモリ/即値は1アクセスごとに約+5クロック。27MHzで数MIPS弱、同クロックのZ80より大幅に速い。MUL/DIV/MODは+17クロック前後。

## 9. 「PC-98風OS」を動かすために足りないもの

CPU側の前提（1MiB空間、seg:off、INTによるBIOS/DOS呼び出し、16bit I/Oポート、割り込み）は揃っている。ただしOS本体を動かすには、次の周辺が別途必要:

1. **メモリ**: BSRAMは約46KB。MiB級には内蔵PSRAM(8MB)のコントローラが要る（バスreadyで接続可能）。
2. **表示**: テキスト表示は実装済み（§11）。漢字ROM・グラフィックプレーン(PC-98のGVRAM)は未実装。
3. **入力**: 9KにPS/2は無いため、当面はUART端末またはPMODキーボード。
4. **記憶装置**: SPIフラッシュ/SDカード（PMOD）。
5. **ソフト**: x86互換ではないので、OSはNex16用に作る（コンパイラ/BIOS/DOS相当）。

## 10. 既知の制限

- 逆方向ブロック転送は LDDR/LDDRB のみ（FILLの逆方向なし）。
- MMU・特権レベルなし。NMI入力は端子のみで、SoCでは未接続(0固定)。
- 乗算器(DSP)は使わず逐次演算のため、乗算は約17クロック。

## 11. テキスト表示（PC-98風）

- **画面**: 80桁×25行、文字8×16ドット、640×400を640×480@60Hzの中央に配置（上下40ライン黒枠）。8色（G/R/Bの1ビットずつ）、背景は黒。
- **VRAM**: 文字面 `A0000`（1セル=1ワード、下位バイト=ANKコード、上位バイトは漢字用に予約）、属性面 `A2000`。セル番号 n の位置は `n*2`。2000セル。
- **属性バイト**（PC-98準拠）: `[7]=G [6]=R [5]=B [4]=縦線 [3]=下線 [2]=反転 [1]=点滅 [0]=表示`。標準の白は `E1`。
- **カーソル**: ポート0040にセル番号、0041に b0=表示 b1=点滅(約2Hz)。カーソルは反転ブロック。
- **構成**: `nex16_vram`（BSRAM単一ポート3個をCPUとビデオで時分割共有）→ `nex16_video`（タイミング、VRAM→フォントROM→シフタのパイプライン）→ `nex16_dvi_tx`（TMDS 8b/10b ×3 + OSER10 + ELVDS_OBUF）→ HDMIコネクタ（DVI信号）。ビデオは8ピクセル(8クロック)ごとに1サイクルだけVRAMを使い、その間にCPUが重なると1クロック待たされる（オープンソースの配置配線がデュアルポートBSRAMを配置できないため、この構成にした）。
- **フォント**: `sw/font8x16.hex`（Linuxコンソールの Fixed 8x16 = X11 misc-fixed 由来。256文字、ASCIIとLatin-1/15）。`tools/psf2hex.c` でPSFから変換。PC-98の半角カナは未収録。
- **CPUからの使い方**: `ES=A000` として `fill`/`ldir` でクリア・スクロール（ブートROMの `conout` が実例）。
- **クロック**: 27MHz→rPLL(IDIV=2, FBDIV=13, ODIV=4)で126MHz→÷5で25.2MHz。**CPUも映像もこの25.2MHzの1本のクロックで動く**（クロック跨ぎなし）。UART専用版(`nex16_top_uart`)だけは27MHz直結で、映像は使わない。
- **制限**: 漢字・グラフィック面なし。ブートROMのコンソールはポーリングで、1行スクロール（LDIR 2面、約5万クロック=25.2MHzで2〜3ms程度の見積もり）の間はCPUが受信を読めない。その間の受信は64バイトのFIFOが受けるので、115200bpsで数十文字程度の貼り付けは取りこぼさない（それ以上は溢れる）。

## 12. 回路図

`docs/schematic.png`（原本 `docs/schematic.svg`、`make schematics` で再生成）に1枚でまとめてある。上から順に:

1. SoC全体（クロック/リセット、CPU、システムバス、メモリ、I/O、映像、HDMI、基板部品）
2. CPUのデータパスと制御（レジスタファイル、ALU、MUL/DIV、アドレス生成、BIU、割り込み）
3. Tang Nano 9Kのピンと基板上部品の接続

ブロック/信号レベルの回路図で、ゲートレベルの全結線図ではない（FPGAでは合成後ネットリストが実体で約9000セルあり、図にできない）。信号名・状態名はRTLに合わせてある。

# Nex16

16ビットCPU「Nex16」と、Tang Nano 9K (GW1NR-9) 向けの参照SoC。Verilog-2005。Z80のような汎用レジスタ型で、8086/PC-98と同じセグメント:オフセット方式(1MiB)を持つ。PC-98風の80x25テキスト表示(HDMI)付き。

- 仕様: [docs/SPEC.md](docs/SPEC.md)
- 実機で動かす手順（書き込み済みビットストリーム付き）: [docs/BRINGUP.md](docs/BRINGUP.md)
- 回路図: [docs/schematic.png](docs/schematic.png)
- 画面(シミュレーション): [docs/screenshots/text_display_sim.png](docs/screenshots/text_display_sim.png)

## ビルドとテスト

必要なもの: gcc, make, iverilog, yosys。画像生成に imagemagick, librsvg2-bin。Pythonは不要。

```
make test        # アセンブル → ISAセルフテスト、ブート/UART、TMDS、画面1フレーム
make synth-uart  # UART専用版(映像なし)を合成 → make pnr-uart で.fs生成 → make flash-uart で書き込み
make synth       # HDMI版を合成(リソース量を表示)、make pnr で.fs生成、make flash で書き込み
```

## 構成

| ディレクトリ | 内容 |
|---|---|
| rtl/ | CPU, BIU, ALU, SoC, UART, テキストVRAM, ビデオ, TMDS/DVI, トップ |
| sw/ | セルフテスト、ブートROM(アセンブリ)、フォント |
| sim/ | テストベンチ |
| tools/ | アセンブラ(C)、PSFフォント変換(C) |
| constraints/ | Tang Nano 9K ピン制約 |
| prebuilt/ | アセンブル済みROMイメージと、書き込み用ビットストリーム(.fs) |

実機(配置配線・HDMI出力)は未確認。詳細は docs/SPEC.md の「検証状況」を参照。

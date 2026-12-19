# 実機で動かす手順 (Tang Nano 9K)

用意するもの: Tang Nano 9K 本体、USB-Cケーブル、パソコン（Windows/Mac/Linux）。HDMI版は HDMIケーブルとモニタ。

ビットストリームは作成済みなので、**自分でビルドしなくても書き込めます**（`prebuilt/`）。

| ファイル | 内容 | 使い方 |
|---|---|---|
| `prebuilt/nex16_uart.fs` | CPU + UART + LEDのみ（映像なし） | **最初にこちら**。CPUの動作確認用 |
| `prebuilt/nex16_hdmi.fs` | 80x25テキスト画面をHDMI出力 + UART | UART版で動いてから |

## 1. 書き込み

どちらかの方法で `.fs` を書き込みます。

**A. Gowin Programmer（Windows/Mac、GUI）**
1. Gowin社のサイトから Gowin EDA（Education版が無償）をダウンロードして、付属の *Programmer* を使う。
2. USB-Cで接続し、Programmerでデバイスを検出（GW1NR-9C）。
3. 動作モードに `SRAM Program`（一時書き込み）を選び、`.fs` を指定して書き込む。電源を切ると消えるので、失敗してもやり直せる。
4. 電源を入れ直しても残したいときは `embFlash Mode`/外部フラッシュ書き込みを選ぶ（まずSRAMで確認してから）。

**B. openFPGALoader（Linux/Mac/Windows、コマンド）**
```
openFPGALoader -b tangnano9k prebuilt/nex16_uart.fs        # 一時書き込み(SRAM)
openFPGALoader -b tangnano9k -f prebuilt/nex16_uart.fs     # フラッシュに保存
```

## 2. UART版の確認（最初）

1. `nex16_uart.fs` を書き込む。
2. LEDを見る（基板の6個のLED、点灯が「オン」）:
   - **LED5がゆっくり点滅(約1.2秒周期)**: ビットストリームが入り、27MHzクロックが動いている。
   - LED0 → LED0-1 → LED0-2 の順に点灯が増え、最後に **LED0-2が点灯したまま**: CPUが動いて起動完了。
3. シリアルターミナル（Tera Term / PuTTY / `screen` など）を開く: ボーレート115200、8N1、フロー制御なし。BL702は2つのシリアルポートを出すことがあるので、片方ずつ試す。
4. 画面に `Nex16 ready` が出る。キーを押すとエコーされ、LEDにも文字コードの下位ビットが出る。
5. S1ボタンでリセットできる。

| 症状 | 考えられる原因 |
|---|---|
| LED5が点滅しない | 書き込み失敗、またはクロック(pin 52)。書き込みをやり直す |
| LED5は点滅するがLED0-2が点かない | CPUが起動していない: ROM初期化(`rom_boot.hex`)がビットストリームに入っていない可能性。`prebuilt/*.fs`を使う |
| LEDは進むが文字が出ない | シリアルポートの選び間違い、ボーレート違い。もう一方のポートを試す |

## 3. HDMI版の確認

1. `nex16_hdmi.fs` を書き込み、HDMIでモニタにつなぐ。
2. 色付きのデモ画面（タイトル、8色、反転/下線/点滅、ASCII表、`UART console` の行）が出る。UARTで入力した文字は画面下に出る。
3. 映らないとき:
   - LEDが点灯しない/進まない → PLLがロックしていない可能性（HDMI版はCPUもこの25.2MHzで動く）。UART版が動くならCPU自体は問題ない。
   - LEDは進むが画面が黒/「信号なし」 → HDMIの出力段（PLL係数・ピン極性・疑似LVDS）の問題。別のモニタやケーブルで試す。`constraints/tangnano9k.cst` のTMDSピンのP/Nを基板回路図と照合する。
   - 画面が乱れる/色がおかしい → タイミング(25.2MHz)の問題。報告してください（シミュレーションでは正常）。

## 4. 自分でビルドする場合

```
make test            # シミュレーション(要 iverilog)
make synth-uart      # UART版を合成 (要 yosys)
make pnr-uart        # 配置配線 + .fs生成 (要 nextpnr-himbaechel, gowin_pack)
make flash-uart      # 書き込み (要 openFPGALoader)
make pnr             # HDMI版 (配置配線に数分かかる)
```
`gowin_pack`（Apicula）はPythonで書かれたツールです。Pythonを避けたい場合は、Gowin EDA（GUI）で `rtl/*.v`、`constraints/*.cst`、`build/rom_boot.hex`、`sw/font8x16.hex` を1つのプロジェクトに入れて、デバイス `GW1NR-LV9QN88PC6/I5` を選んでビルドする。トップは UART版が `nex16_top_uart`、HDMI版が `nex16_top`。

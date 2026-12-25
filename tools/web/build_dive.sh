#!/usr/bin/env bash
# 匯出吃塔怪模式的網頁版。只打包 scenes/dive.tscn 用到的檔案，不動 export_presets.cfg（那份是 iOS 的）。
# 用法：GODOT=godot 執行檔 bash tools/web/build_dive.sh 輸出資料夾
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="$(mkdir -p "${1:?要寫輸出資料夾}" && cd "$1" && pwd)"
KEEP="$(mktemp)"
cp export_presets.cfg "$KEEP"
trap 'cp "$KEEP" export_presets.cfg; rm -f "$KEEP"' EXIT
FILES=$(find scenes/dive.tscn scripts/dive assets/dive/atlas.png assets/dive/audio assets/fonts/Cubic_11.ttf -type f ! -name '*.import' ! -name '*.uid' ! -name 'dive_check.gd' ! -name 'dive_pace.gd' | sort | sed 's|.*|"res://&"|' | paste -sd, )
sed "s|__FILES__|$FILES|" tools/web/dive_presets.cfg > export_presets.cfg
"${GODOT:-godot}" --headless --export-release Dive "$OUT/index.html"
PCK=$(stat -c%s "$OUT/index.pck"); WASM=$(stat -c%s "$OUT/index.wasm")
sed -e "s/__PCK__/$PCK/; s/__WASM__/$WASM/; s/__MB__/$(( (PCK + WASM) / 1000000 ))/" tools/web/dive_index.html > "$OUT/index.html"
ls -la "$OUT"

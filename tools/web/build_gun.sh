#!/usr/bin/env bash
# 匯出往下開槍原型的網頁試玩版。只打包 scenes/gun.tscn 用到的檔案，不動 export_presets.cfg（那份是 iOS 的）。
# 用到新檔案時要加進 gun_presets.cfg 的 export_files，Godot 不會自己跟著 preload 找。
# 用法：GODOT=godot 執行檔 bash tools/web/build_gun.sh 輸出資料夾
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="$(mkdir -p "${1:?要寫輸出資料夾}" && cd "$1" && pwd)"
KEEP="$(mktemp)"
cp export_presets.cfg "$KEEP"
trap 'cp "$KEEP" export_presets.cfg; rm -f "$KEEP"' EXIT
cp tools/web/gun_presets.cfg export_presets.cfg
"${GODOT:-godot}" --headless --export-release Gun "$OUT/index.html"
PCK=$(stat -c%s "$OUT/index.pck"); WASM=$(stat -c%s "$OUT/index.wasm")
sed -e "s/__PCK__/$PCK/; s/__WASM__/$WASM/; s/__MB__/$(( (PCK + WASM) / 1000000 ))/" tools/web/gun_index.html > "$OUT/index.html"
ls -la "$OUT"

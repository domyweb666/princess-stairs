# 變大變小玩法：給多米電腦上 Claude Code 的交接

第四種玩法，標題左下「玩法」切到「變大變小」。原本三種玩法的規則、樓層、難度表沒有改。

## 併回電腦上的完整專案

新檔案整個複製過去就好：

- `scripts/size/`：`size_rules.gd`（規則，繼承 stairs_rules.gd）、`size_levels.gd`（樓層）、`size_table.gd`（難度表）、`size_view.gd`（手勢、畫面、音效）、`size_art.gd`（名字和說明）
- `scripts/lab/size_bot.gd`（模擬玩家）、`scripts/lab/size_check.gd`（檢查）
- `data/stairs_size.json`、`assets/size/`、`tools/art/draw_size.py`（產生 assets/size 的圖）

改過的舊檔案，用這個 PR 的 diff 套上去：

- `scripts/main.gd`：都包在 `size_view` 不是 null 的判斷裡
- `scripts/save_store.gd`：`MODES` 多一個 `size`，存檔多一個 `size_best`，舊存檔直接讀得進來
- `scripts/ui/title_page.gd`：玩法名字一行
- `scripts/ui/result_page.gd`：這個玩法的四格數字和能力圖示
- `scripts/audio.gd`：缺音檔時略過不當掉（公開的 repo 沒有音檔）。有音檔時跟以前一樣

## 檢查

- `godot --headless --path . -s res://scripts/lab/size_check.gd`，最後一行要是「全部通過」
- 自動試玩：`godot --path . -- --autotest --size --tier=高手 --seed=5 <截圖資料夾>`
- 開局就帶能力（只有 debug 版）：`--skills=6,7`，編號照 `size_rules.gd` 的 `Skill`

## 規則重點

- 大小 1 到 4 就是血量。1 鑽得過 1 格寬的窄縫、下樓分數兩倍、再受傷就結束；3 以上站著會壓碎地板。
- 難度都在 `data/stairs_size.json`。畫面會跟著往下的人走，但追不上一路全速掉。
- 16 個能力兩個兩個一對，編號差最後一個位元（`id ^ 1` 是另一半）。手上有一半時，下一個休息層一定出現另一半。
- 音效先借用原本的，還沒有專用的。沒有做這個玩法的成就；衣服只換外觀，不帶能力。

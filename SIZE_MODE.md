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

## 規則重點（第 2 版，2026-12-25 多米試玩後改）

多米玩第 1 版的回報：遊戲機制不明顯、難度太低、不知道怎麼死。所以改成大小不對就過不去，過不去就會被天花板追上。

- 大小 1 到 3 就是血量，開局是 2。1 是最小隻：下樓分數兩倍、再受傷就結束。3 是最大隻：站著也會壓碎普通地板。
- 關卡：鐵板只有一格寬的縫，要最小隻才鑽得過；整排磚塊要不是最小隻才壓得碎（最大隻快很多），磚塊上一定有蛋糕；「二選一」是一半鐵板一半磚塊，兩種大小各走各的。
- 還沒學會的人（這個玩法最高分不到 60）前 15 樓固定照 `size_levels.gd` 的 `LEARN` 排：先教變大，再教變小，再一起來。這幾層比較慢，畫面上有一句話和示範的手。
- 特性（彈簧、尖刺、冰）20 樓以後才出現。
- 卡在關卡上時天花板會把人壓在上面，一直扣到沒有為止。死掉當下停 1.8 秒，大字寫死因、為什麼、下次怎麼做，文字在 `size_view.gd` 的 `_death_lines`。
- 難度都在 `data/stairs_size.json`：`level_ms` 是天花板追多快，`gate_gap` 是關卡隔幾層。
- 第 1 版太簡單時的最高分不算，存檔用 `size_rules` 分辨版本。改規則讓舊分數不公平時把 `SIZE_RULES` 加一。
- 16 個能力兩個兩個一對，編號差最後一個位元（`id ^ 1` 是另一半）。手上有一半時，下一個休息層一定出現另一半。
- 音效先借用原本的，還沒有專用的。沒有做這個玩法的成就；衣服只換外觀，不帶能力。

## 模擬玩家死在哪（只信方向，不信絕對樓數）

| 玩法 | 中位樓層 | 中位時間 | 主要死因 |
| --- | --- | --- | --- |
| 從來不換大小 | 7 | 7 到 9 秒 | 卡在窄縫，被天花板追上 |
| 新手 | 約 20 | 約 15 秒 | 尖刺、天花板、卡關 |
| 一般 | 23 | 16 秒 | 尖刺、卡在窄縫、怪物 |
| 高手 | 約 40，最好的超過 100 | 約 27 秒 | 天花板、尖刺 |

只量「不換大小會不會死」：自動試玩加 `--style=不變`。

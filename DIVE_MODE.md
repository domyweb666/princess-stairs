# 吃塔怪（往下開槍的完整版）

2026-12-25 多米看過往下開槍原型後說：上面改成怪獸在追；以 Downwell 的機制為底，加入 roguelike 和現代要素；不要半成品。獨立場景 `scenes/dive.tscn`，原本三種玩法和前面幾個原型的程式都沒動，這個分支的 iOS 打包從 tf-8 起改成打開就是吃塔怪。

- 電腦上玩：`godot res://scenes/dive.tscn`（方向鍵移動，空白鍵跳和開槍，P 暫停）
- 匯出網頁：`GODOT=godot bash tools/web/build_dive.sh 輸出資料夾`，要上傳的是 index.html、index.js、index.pck、index.wasm 和兩個 worklet.js
- 自動玩給你看：`godot res://scenes/dive.tscn -- --auto=高手 --style=air --touch=1`，加 `--stage=0到8`、`--boss=1` 可以直接跳到那一關或首領，加 `--shots=資料夾` 會存畫面
- 模擬玩家：`godot --headless --script res://scripts/dive/dive_check.gd -- sim 新手 air 20`（手感 初玩／新手／一般／高手，打法 safe／air／never；可加 `gun=laser relic=3 outfit=frog hard=1`）
- 打法另有 `mix`（子彈快沒了才落地）。子彈和落地的取捨怎麼調的、量到什麼，在 `docs/dive/5_取捨.md`
- 量節奏（掉多快、牠貼多近、多久一次驚險）：`godot --headless --script res://scripts/dive/dive_pace.gd -- 新手 air 8`，新舊比較在 `docs/dive/4_節奏.md`
- 網頁測試：網址加 `?debug&pilot=pro` 會回報狀態和模擬玩家的建議，再加 `&start=9` 從第 9 關開始，`&hp=1` 血一直補滿
- 真的瀏覽器自動玩：`tools/web/test/`，用法在裡面的 README
- 量手感和預告：`… dive_check.gd -- feel`；只打首領：`… dive_check.gd -- boss 0 一般 20`

| 檔案 | 做什麼 |
|---|---|
| `docs/dive/` | Downwell 研究、設計、過關標準和結果 |
| `scripts/dive/dive_data.gd` | 所有數值、武器、寶物、衣服、關卡、說明文字。要調難度先看這份 |
| `scripts/dive/dive_levels.gd` | 手排的關卡段落和隨機拼法，用字元拼的，一排 14 格 |
| `scripts/dive/dive_rules.gd` | 規則，不碰畫面，固定一秒 60 拍 |
| `scripts/dive/dive_beast.gd`、`dive_boss.gd` | 追人的吃塔怪、三場首領戰 |
| `scripts/dive/dive_view.gd`、`dive_art.gd`、`dive_face.gd` | 操作、打擊感、畫面 |
| `scripts/dive/dive_ui.gd`、`dive_sound.gd`、`dive_save.gd` | 介面、聲音、存檔 |
| `scripts/dive/dive_bot.gd`、`dive_check.gd`、`dive_pace.gd` | 模擬玩家、檢查、量節奏 |
| `tools/dive_art/` | 畫新圖的程式。改完依序跑 beast.py、things.py、pack.py，再 `godot --headless --import` |
| `tools/dive_audio/make.py` | 產生音樂和音效，`make.py music`、`make.py sfx`，或 `make.py layers`（只做連擊的疊層和風聲） |

## 從 Downwell 拿來的（只拿機制，沒有用它的圖、名字、音樂、關卡）

一顆按鈕：站著跳、空中往下射。開槍會煞車（只煞掉一部分，掉得夠快還能直接撞破磚），子彈有限，落地補滿，踩怪只補 3 發。踩得到和踩不到的怪分開。不落地就累積連擊，落地結帳、連擊歸零。側洞裡時間停住，可以換傘、買東西。過關三選一。有幾個寶物的規則也是同一類（踩了會爆、跟班一起射、寶石換子彈、磁鐵、碎磚傷人、受傷後無敵久一點），名字、圖和數值是自己的。

## 這個遊戲自己的

1. **吃塔怪**：貼在後面追，隔幾秒張大嘴衝一次。直直往下掉剛好躲得過，煞車或站著就會被咬。牙齒擦過又逃掉算「驚險」：子彈補滿、連擊加二、往下衝一段。漏掉的怪會被牠吃掉，牠就更兇；打倒怪會讓牠退後。踩炸彈史萊姆留下的炸彈，被牠吞了會暈。
2. **連擊就是油門**：4 連擊加速、傷害加倍；12 連擊再加速、子彈貫穿；28 連擊變流星，2.8 秒內什麼都撞得破，之後每多連 34 隻再來一次。音樂、風聲、速度線跟著變快。落地結帳後歸零（12 連擊補 1 血，28 連擊彈匣多 1 發）；被咬會掉回第一檔。
3. **牠就是首領**：每區最後牠跳到下面等你，臉朝上張嘴。躲在牆邊會被爪子掃。第二區多一個大鐘擺，第三區牠的半邊臉會燒起來。
4. **走路線**：樓梯間兩個洞通到不同的下一關（商店街、武器庫、金庫、怪窩、捷徑）。
5. **流派**：同一路的寶物湊 2 件、3 件各啟動一個效果，選卡會偏向已經在走的路。六路的效果和量到的差距在 `docs/dive/6_流派.md`。
6. **越玩越多**：撿過的寶石會一路解開八把傘、27 個寶物、八套衣服（每套規則不同），通關後塔會長高。

畫面規矩：**紅色的不能踩，其他顏色都能踩**。

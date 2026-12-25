# 用真的瀏覽器測吃塔怪

先 `bash tools/web/build_dive.sh 輸出資料夾` 匯出，再到這個資料夾：

1. `npm install`（只裝 playwright-core 和 @sparticuz/chromium，Linux 用；Windows 請把 lib.mjs 的 executablePath 改成自己的 Chrome）
2. `node play.mjs 資料夾 8101 touch 200 a 'debug&pilot=pro' 390 844`：自動玩 200 秒，畫面存 /tmp/a_*.png，最後印出局數、首領、格數、錯誤。touch 改 key 就是鍵盤
3. `node keep.mjs 舊版資料夾 新版資料夾`：暫停、重來、重整、舊存檔讀不讀得回來
4. `node perf.mjs 資料夾 8121`：每秒幾格

網址參數：`start=1到9` 從哪一關開始，`hp=1` 血一直補滿。

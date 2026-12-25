# 第一次送 TestFlight：多米要親手做的三件事

打包流程在 `.github/workflows/ios.yml`，跟蘿蔔旅行同一套。下面三件要登入 Apple 或碰到金鑰，只有你能做。

## 一、登記 App ID

1. 開 https://developer.apple.com/account/resources/identifiers/list ，按「+」，選 App IDs、App。
2. Description 填 `Princess Stairs`。
3. Bundle ID 選 Explicit，填 `org.domyweb.princess`。上架後不能改。
4. Capabilities 不用勾，Continue、Register。

## 二、在 App Store Connect 建 app 記錄

1. 開 https://appstoreconnect.apple.com/apps ，按「+」、New App，勾 iOS。
2. Name 填 `公主下樓梯`，被用掉了就換一個，上架前還能改。
3. Primary Language 選 Chinese (Traditional)，Bundle ID 選 `org.domyweb.princess`。
4. SKU 填 `princess-ios`，User Access 選 Full Access，Create。
5. 類別選遊戲，不要勾兒童類別。

## 三、放六個 secrets

開 https://github.com/domyweb666/princess-stairs/settings/secrets/actions ，按 New repository secret，一個一個加。跟蘿蔔旅行那個 repo 放的一模一樣：`APPLE_DIST_P12_BASE64`、`APPLE_DIST_P12_PASSWORD`、`APPLE_TEAM_ID`、`ASC_PRIVATE_KEY`（或 `ASC_KEY_P8_BASE64`）、`ASC_KEY_ID`、`ASC_ISSUER_ID`。GitHub 不給人讀出來，要從你電腦上原本的檔案再放一次。

## 之後每出一版

改 `testflight_notes.txt` 的測試說明，提交，然後跑 `bash tools/ios/publish.sh "這版改了什麼" tf-1`。標籤下一版用 tf-2，不能重複。

吃塔怪在 `claude/dive-tension` 分支，改跑 `bash tools/ios/publish_dive.sh "這版改了什麼" tf-8`。這個分支的 iPhone 版打開就是吃塔怪（`export_presets.cfg` 的 `custom_features="dive"`），拿掉那行就變回原本的遊戲。

不要直接 `git push`：這台電腦的歷史裡有不能公開的音檔，發布腳本只會放打包要用的檔案，音檔先加密。`AUDIO_KEY` 是解音檔的密碼，已經放好了。

版號在 `export_presets.cfg` 的 `short_version`。

上架前把 `scripts/ads_admob.gd` 的兩個測試廣告編號，和 `project.godot` 的 AdMob App ID（`admob/general/ios/app_id`，沒寫就是 Google 的測試編號）換成你的。

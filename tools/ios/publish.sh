#!/usr/bin/env bash
# 把目前提交的版本發布到公開的 GitHub repo。只放打包要用的檔案，音檔加密（音樂授權不准散布原檔）。
# 完整歷史只留在這台電腦。公開的那份在本機分支 public，對應 GitHub 的 main。
# 用法：bash tools/ios/publish.sh "這版改了什麼" [標籤，例如 tf-1；有標籤就會送 TestFlight]
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
MSG="${1:?要寫這版改了什麼}"
TAG="${2:-}"
KEY=.secrets/audio.key
KEEP=(.github .gitignore addons assets data export_presets.cfg main.tscn project.godot scenes scripts tools/ios)
DROP=(assets/audio assets/scene assets/player.png assets/player.png.import)

[ -z "$(git status --porcelain)" ] || { echo "還有沒提交的修改，先提交再發布"; exit 1; }
[ -s "$KEY" ] || { echo "找不到 $KEY（解音檔的密碼，GitHub 的 AUDIO_KEY 是同一個）"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export GIT_INDEX_FILE="$TMP/index"
git ls-tree -r HEAD -- "${KEEP[@]}" | git update-index --index-info
git rm -rq --cached -- "${DROP[@]}"

# 音檔沒變就沿用上次加密好的，不然每次都多 15 MB
AUDIO="$(git rev-parse HEAD:assets/audio)"
if [ "$(git show public:tools/ios/audio.tree 2>/dev/null || true)" = "$AUDIO" ]; then
  ENC="$(git rev-parse public:tools/ios/audio.enc)"
else
  git archive HEAD assets/audio | openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -md sha256 -salt -pass "file:$KEY" -out "$TMP/audio.enc"
  ENC="$(git hash-object -w --no-filters "$TMP/audio.enc")"
fi
git update-index --add --cacheinfo "100644,$ENC,tools/ios/audio.enc"
git update-index --add --cacheinfo "100644,$(echo "$AUDIO" | git hash-object -w --stdin),tools/ios/audio.tree"
git update-index --add --cacheinfo "100644,$(git rev-parse HEAD:tools/ios/public_README.md),README.md"

# 保險：沒加密的音檔絕對不能在裡面
if git ls-files | grep -iE '\.(ogg|wav|mp3|flac|pdf)$' | grep -v '^addons/admob/assets/music.ogg$'; then
  echo "上面這些檔不能公開，停止"; exit 1
fi

TREE="$(git write-tree)"
PARENT=()
if git rev-parse -q --verify public >/dev/null; then PARENT=(-p public); fi
export GIT_AUTHOR_NAME=domyweb666 GIT_AUTHOR_EMAIL=255560332+domyweb666@users.noreply.github.com
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
git update-ref refs/heads/public "$(git commit-tree "$TREE" ${PARENT[@]+"${PARENT[@]}"} -m "$MSG")"
unset GIT_INDEX_FILE
echo "公開版：$(git ls-tree -r public | wc -l) 個檔"
if [ "${DRY_RUN:-}" = 1 ]; then echo "只做到本機，沒有推"; exit 0; fi
git push origin public:main
if [ -n "$TAG" ]; then git tag "$TAG" public && git push origin "refs/tags/$TAG"; fi

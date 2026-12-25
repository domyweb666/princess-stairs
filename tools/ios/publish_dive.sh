#!/usr/bin/env bash
# 吃塔怪這條線的發布。publish.sh 是給 master 用的，這個分支沒有未加密的 assets/audio，不能用那支。
# 把目前提交的內容（拿掉 .vibe）疊在 GitHub 的同名分支上推出去；GitHub 的 main 不動。
# 用法：bash tools/ios/publish_dive.sh "這版改了什麼" [標籤，例如 tf-8；有標籤就會送 TestFlight]
# 先看會推什麼：DRY_RUN=1 bash tools/ios/publish_dive.sh "試跑"
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
MSG="${1:?要寫這版改了什麼}"
TAG="${2:-}"
NAME=claude/dive-tension
[ "$(git branch --show-current)" = "$NAME" ] || { echo "要在 $NAME 分支上跑"; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "還有沒提交的修改，先提交再發布"; exit 1; }
git fetch -q origin
PARENT="$(git rev-parse -q --verify "refs/remotes/origin/$NAME" || git rev-parse refs/remotes/origin/claude/dive-fast)"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export GIT_INDEX_FILE="$TMP/index"
git read-tree HEAD
git rm -rq --cached --ignore-unmatch -- .vibe .secrets .claude
# 保險：只有自己合成的 assets/dive/audio 可以不加密
if git ls-files | grep -iE '\.(ogg|wav|mp3|flac|pdf|key|p8|p12)$' | grep -vE '^(assets/dive/audio/|addons/admob/assets/music\.ogg$)'; then
  echo "上面這些檔不能公開，停止"; exit 1
fi
TREE="$(git write-tree)"
unset GIT_INDEX_FILE
export GIT_AUTHOR_NAME=domyweb666 GIT_AUTHOR_EMAIL=255560332+domyweb666@users.noreply.github.com
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
OUT="$(git commit-tree "$TREE" -p "$PARENT" -m "$MSG")"
echo "會推出去的改動（跟 GitHub 上比）："
git -c core.quotepath=false diff --stat "$PARENT" "$OUT"
if [ "${DRY_RUN:-}" = 1 ]; then echo "只做到本機，沒有推"; exit 0; fi
git push origin "$OUT:refs/heads/$NAME"
if [ -n "$TAG" ]; then git tag "$TAG" "$OUT" && git push origin "refs/tags/$TAG"; fi

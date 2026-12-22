#!/usr/bin/env bash
# Builds the chats of docs/learn into FOLDER: the English ones at its top,
# the Japanese ones in FOLDER/ja. dialogue (https://github.com/meganemura/dialogue)
# draws them. It is fetched at one commit, so a change there reaches the site
# only when this pin moves. DIALOGUE names a checkout to use in its place.
#
# usage: docs/learn/build.sh FOLDER
set -euo pipefail

PIN=e741a128d15e36ec7125bd290288915b6cba5698
here=$(cd "$(dirname "$0")" && pwd)
out=${1:?usage: docs/learn/build.sh FOLDER}

if [ -z "${DIALOGUE:-}" ]; then
  DIALOGUE=$(mktemp -d)
  git -C "$DIALOGUE" init -q
  git -C "$DIALOGUE" fetch -q --depth 1 https://github.com/meganemura/dialogue "$PIN"
  git -C "$DIALOGUE" checkout -q FETCH_HEAD
fi

# The two languages link to each other by the names of their chats, so a chat
# that only one of them has stops the build.
diff <(cd "$here/en" && ls) <(cd "$here/ja" && ls)

mkdir -p "$out"
node "$DIALOGUE/bin/dialogue.js" build "$here/en" --out "$out"
node "$DIALOGUE/bin/dialogue.js" build "$here/ja" --out "$out/ja"

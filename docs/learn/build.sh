#!/usr/bin/env bash
# Builds the chats of docs/learn into FOLDER: the English ones at its top,
# the Japanese ones in FOLDER/ja. dialogue (https://github.com/meganemura/dialogue)
# draws them. It is fetched at one commit, so a change there reaches the site
# only when this pin moves. DIALOGUE names a checkout to use in its place.
#
# usage: docs/learn/build.sh FOLDER
set -euo pipefail

PIN=c75cea297a19e937d7f6b8fa422299865ed93872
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
ruby "$here/navigation.rb" "$out"

# The chats once had their number in the file name, and people may hold a
# link to one. Each old address leads to the chat that took its place.
moved=(
  01-the-typo:the-typo 02-your-app:your-app 03-unknowns:unknowns
  04-the-running-app:the-running-app 05-rails-methods:rails-methods
  06-your-own-code:your-own-code 07-lean:what-is-proved 08-how-far:how-far
)
for pair in "${moved[@]}"; do
  for folder in "$out" "$out/ja"; do
    [ -f "$folder/${pair#*:}.html" ]
    printf '<!doctype html><meta charset="utf-8"><title>Moved</title><meta http-equiv="refresh" content="0; url=%s.html"><a href="%s.html">%s</a>\n' \
      "${pair#*:}" "${pair#*:}" "${pair#*:}" > "$folder/${pair%%:*}.html"
  done
done

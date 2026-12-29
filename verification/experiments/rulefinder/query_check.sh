#!/bin/sh
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -f "$tmp/Query.lean" "$tmp/All.lean" "$tmp/base" "$tmp/all" "$tmp/missing"; rmdir "$tmp"' EXIT
ruby query_shop.rb
ruby query.rb > "$tmp/Query.lean" 2>"$tmp/base"
diff Query.lean "$tmp/Query.lean"
ruby query.rb --all > "$tmp/All.lean" 2>"$tmp/all"
grep -Fvx -f "$tmp/all" "$tmp/base" > "$tmp/missing" || test "$?" = 1
test ! -s "$tmp/missing"
test "$(grep -c '^theorem query_' "$tmp/Query.lean")" = 7
test "$(grep -c '^theorem query_' "$tmp/All.lean")" = 18
lean "$tmp/Query.lean"
lean "$tmp/All.lean"
ruby transfer.rb
cat "$tmp/All.lean" Last.txt > "$tmp/Query.lean"
lean "$tmp/Query.lean"
ruby representatives.rb

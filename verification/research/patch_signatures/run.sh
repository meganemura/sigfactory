#!/usr/bin/env bash
# Writes what a target app's signatures were before one commit of its own
# history and after it, for a trial of `sigfactory rbs --since`.
#   run.sh <target> <commit> <output folder>
# The "after" side is the app at the version pinned here, and the "before"
# side is that same app with the one commit taken back out, so no other
# version of the app runs and its lock stays as it is. A commit whose tests
# have changed since is taken out without its tests.
set -euo pipefail
target=$1 commit=$2 out=$3
root=$(cd "$(dirname "$0")/../../.." && pwd)
source=$root/verification/targets/$target
app=$out/app
mkdir -p "$out"
out=$(cd "$out" && pwd) app=$out/app
git -C "$source" fetch -q --depth 2 origin "$commit"
git -C "$source" diff-tree -p --binary "$commit^" "$commit" > "$out/commit.patch"
bash "$root/verification/targets/run.sh" "$target" "$out/prep" --prepare-only > "$out/prep.log" 2>&1
bash "$root/verification/targets/gem_app.sh" "$target" "$app" > "$out/init.log" 2>&1
export RAILS_ENV=test
unset BUNDLE_GEMFILE RUBYOPT
cd "$app"
rm -rf .git
git init -q
git config user.name trial
git config user.email trial@example.com
printf '\nSigfactory.infer_types = true\n' >> config/sigfactory.rb
without=()
git apply -R --check "$out/commit.patch" 2> /dev/null || without=(--exclude='test/*' --exclude='spec/*')
echo "left out: ${without[*]:-nothing}" > "$out/status.txt"
timed() {
  local start=$SECONDS code=0
  "${@:3}" > "$out/$2" 2> "$out/$2.err" || code=$?
  echo "$1 $code $((SECONDS - start))s" >> "$out/status.txt"
}
# What `check` prints on a side, and every call as its checker typed it: the
# places outside the patch that a changed signature reaches.
look() {
  timed "check $1" "$1.check.json" bundle exec sigfactory check --json --no-baseline
  PLACES_CALLS="$out/$1/calls.json" timed "calls $1" "$1.stats.json" bundle exec ruby "$root/verification/research/patch_signatures/cli.rb" stats --frozen --json app lib
}
keep() {
  mkdir -p "$out/$1"
  cp -r app lib config sig "$out/$1/"
  cp .sigfactory/results.json "$out/$1/"
}
git apply -R "${without[@]}" "$out/commit.patch"
timed "rbs before" before.log bundle exec sigfactory rbs
keep before
look before
git add -A -f sig/sigfactory
git add -A
git commit -qm before
git apply "${without[@]}" "$out/commit.patch"
if [[ -n ${SINCE:-} ]]; then
  timed "rbs --since HEAD" since.txt bundle exec sigfactory rbs --since HEAD
else
  timed "rbs after" after.log bundle exec sigfactory rbs
fi
keep after
look after
git diff -- sig/sigfactory > "$out/sig.diff"
if [[ -n ${SINCE:-} ]]; then
  timed "rbs --since HEAD again" again.txt bundle exec sigfactory rbs --since HEAD
else
  timed "rbs again" again.log bundle exec sigfactory rbs
fi
tar czf "$out/kept.tgz" -C "$out" before after commit.patch sig.diff status.txt $(cd "$out" && ls ./*.log ./*.json ./*.txt ./*.err)
cat "$out/status.txt"

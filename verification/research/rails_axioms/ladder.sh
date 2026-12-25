#!/usr/bin/env bash
# Measures what each source of types is worth in one app: the app runs with
# everything, then again with sources taken away (ladder_cli.rb).
#   ladder.sh <gem_app.sh copy> <output folder> [ceiling]
# With `ceiling` the runs add sources in place of taking them away (oracle.rb).
# Two runs at a time, each in a copy of its own with the facts of one boot.
set -uo pipefail
app=$1 out=$2
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
export RAILS_ENV=test
unset BUNDLE_GEMFILE RUBYOPT
printf '\nSigfactory.infer_types = true\n' >> "$app/config/sigfactory.rb"

folders() { bundle exec ruby -r"$here/../../targets/declaration_coverage" -e 'puts DeclarationCoverage.folders(Dir.pwd)'; }

one() {
  local name=$1 dir=$2 from=$SECONDS
  cd "$dir" || return
  LADDER="$3" bundle exec ruby "$here/ladder_cli.rb" rbs > "$out/$name.log" 2>&1
  echo "$name rbs $? $((SECONDS - from))s" >> "$out/status.txt"
  LADDER="$3" LADDER_CALLS="$out/$name.calls.json" bundle exec ruby "$here/ladder_cli.rb" stats --frozen --json $(folders) > "$out/$name.stats.json" 2>> "$out/$name.log"
  echo "$name stats $? $((SECONDS - from))s" >> "$out/status.txt"
  bundle exec scarp check --severity-level=error 2>&1 | grep -A6 'RBS::' > "$out/$name.rbs-errors.txt"
  tar czf "$out/$name.tgz" sig/sigfactory .sigfactory/results.json $(ls .sigfactory/ledger*.tsv 2>/dev/null)
}

(export SIGFACTORY_LEDGER=1; one full "$app" "")
cp -r "$app/.sigfactory/facts" "$app/.sigfactory/facts.json" "$out/"
rm -f "$app"/.sigfactory/ledger*.tsv
export LADDER_NO_BOOT=1
copy() { cp -a "$app" "$app-$1"; rm -f "$app-$1/.sigfactory/results.json"; one "$1" "$app-$1" "$2"; rm -rf "${app:?}-$1"; }
export -f one copy folders
export app out here
conditions=(
  'rails|contracts=rails reader=off'
  'bare|contracts=none models=off reader=off'
  'models|contracts=none reader=off'
  'gems|reader=off'
  'norails|without=rails'
  'premises|premises=off'
  'no_activerecord|without=activerecord'
  'no_actionpack|without=actionpack'
  'no_activesupport|without=activesupport'
  'no_actionview|without=actionview'
)
[ "${3:-}" = ceiling ] && conditions=('oracle_rails|oracle=rails' 'oracle_all|oracle=all' 'oracle_outside|oracle=outside')
printf '%s\n' "${conditions[@]}" |
  xargs -P 2 -I{} bash -c 'line="{}"; copy "${line%%|*}" "${line#*|}"'
cat "$out/status.txt"

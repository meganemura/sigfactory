#!/usr/bin/env bash
# Writes what a count of the places with no type reads from one app: the
# signatures, the decisions with their reasons, the ledger, the facts, and the
# calls as the checker typed them.
#   run.sh <gem_app.sh copy> <output folder>
set -uo pipefail
app=$1 out=$2
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
export RAILS_ENV=test SIGFACTORY_LEDGER=1
unset BUNDLE_GEMFILE RUBYOPT
cd "$app" || exit 1
printf '\nSigfactory.infer_types = true\n' >> config/sigfactory.rb
bundle exec ruby "$here/cli.rb" rbs > "$out/full.log" 2>&1
echo "rbs $? ${SECONDS}s" >> "$out/status.txt"
PLACES_CALLS="$out/full.calls.json" bundle exec ruby "$here/cli.rb" stats --frozen --json $(bundle exec ruby -r"$here/../../targets/declaration_coverage" -e 'puts DeclarationCoverage.folders(Dir.pwd)') > "$out/full.stats.json" 2>> "$out/full.log"
echo "stats $? ${SECONDS}s" >> "$out/status.txt"
tar czf "$out/full.tgz" sig/sigfactory .sigfactory/results.json .sigfactory/ledger*.tsv
cp -r .sigfactory/facts .sigfactory/facts.json "$out/"
cat "$out/status.txt"

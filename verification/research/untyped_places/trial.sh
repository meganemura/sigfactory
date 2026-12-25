#!/usr/bin/env bash
# Runs the count for one arm on one app, and keeps what `check` says.
#   base      the app as it is
#   nofakes   the tests without the methods and objects they put in the app's place
#   notests   no test at all
#   trial.sh <gem_app.sh copy> <output folder> <arm>
set -uo pipefail
app=$1 out=$2 arm=$3
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
case $arm in
  base) ;;
  nofakes) ruby "$here/without_fakes.rb" "$app" > "$out/removed.txt" || exit 1 ;;
  notests) (cd "$app" && rm -rf ./test ./spec) ;;
  *) echo "no such arm: $arm"; exit 1 ;;
esac
export PLACES_ARM=$arm
bash "$here/run.sh" "$app" "$out"
(cd "$app" && unset BUNDLE_GEMFILE RUBYOPT && RAILS_ENV=test bundle exec ruby "$here/cli.rb" check --frozen > "$out/check.txt" 2>&1)
rm -rf "${out:?}/facts"

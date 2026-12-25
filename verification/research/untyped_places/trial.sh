#!/usr/bin/env bash
# Runs the count once for each arm of accessor_trial.rb, each on a copy of its
# own of one app, and keeps what `check` says of each.
#   trial.sh <gem_app.sh copy> <output folder>
set -uo pipefail
app=$1 out=$2
here=$(cd "$(dirname "$0")" && pwd)
for arm in base texts objects calls; do
  cp -a "$app" "$app-$arm"
  PLACES_ARM=$arm bash "$here/run.sh" "$app-$arm" "$out/$arm"
  (cd "$app-$arm" && unset BUNDLE_GEMFILE RUBYOPT && PLACES_ARM=$arm RAILS_ENV=test bundle exec ruby "$here/cli.rb" check --frozen > "$out/$arm/check.txt" 2>&1)
  rm -rf "${out:?}/$arm/facts"
done

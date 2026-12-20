#!/usr/bin/env bash
# Keep raw method names and failure logs off the public targets branch.
# A timeout or a failed comparison must never turn into a zero measurement.
set -euo pipefail
destination=$1
shift
mkdir -p "$(dirname "$destination")"
if timeout 240s bundle exec ruby verification/metrics/verified_rbs.rb "$@" 2>"$destination.log" |
   ruby verification/metrics/coverage_summary.rb >"$destination.tmp" 2>>"$destination.log"; then
  mv "$destination.tmp" "$destination"
else
  echo "::warning::Verified RBS comparison failed or timed out"
  echo '{"status":"failed"}' >"$destination"
fi

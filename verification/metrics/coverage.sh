#!/usr/bin/env bash
# Keep raw method names and failure logs off the public targets branch.
# A timeout or a failed comparison must never turn into a zero measurement.
# The per-method report goes beside the aggregate as NAME-methods.json, for
# the run's artifact only; it names methods, so it never enters the branch.
# Finding the contracts behind unclaimed definitions runs until 200 seconds
# after the start, so the whole run stays inside the timeout whatever the
# comparison took; the report says if it stopped. The timeout leaves room for
# a big app: Lobsters took 290 seconds with 5,000 typed rows, on 4 cores.
# TARGET names the app.
set -euo pipefail
destination=$1
shift
methods=${destination%.json}-methods.json
mkdir -p "$(dirname "$destination")"
phase_file="$destination.phase"
rm -f "$methods" "$phase_file"
export SIGFACTORY_VERIFICATION_PHASE_FILE="$phase_file"
if timeout 600s bundle exec ruby verification/metrics/verified_rbs.rb --methods "$methods" --attribute-until 200 ${TARGET:+--app "$TARGET"} "$@" 2>"$destination.log" |
   ruby verification/metrics/coverage_summary.rb >"$destination.tmp" 2>>"$destination.log"; then
  mv "$destination.tmp" "$destination"
else
  codes=("${PIPESTATUS[@]}")
  phase=startup
  if [[ -f $phase_file ]]; then
    case "$(cat "$phase_file")" in
      workspace) phase=workspace ;;
      compare) phase=compare ;;
      attribution) phase=attribution ;;
      report) phase=report ;;
      *) phase=unknown ;;
    esac
  fi
  case "${codes[0]}" in
    124) reason=timeout ;;
    0) reason=summary ;;
    *) reason=producer ;;
  esac
  echo "::warning::Verified RBS check failed (reason=$reason phase=$phase)"
  echo '{"status":"failed"}' >"$destination"
  # A timeout can also arrive after the method report was written.
  # Preserve explicit comparison failures, never a stale success.
  rm -f "$destination.tmp"
  # Require JSON after RUBYOPT has activated the bundle when run under Bundler.
  if ! ruby -e 'require "json"; exit(JSON.parse(File.read(ARGV.fetch(0))).fetch("measured") == false)' "$methods" 2>>"$destination.log"; then
    echo '{"format":1,"measured":false,"failure":"the comparison failed or timed out"}' >"$methods"
  fi
fi

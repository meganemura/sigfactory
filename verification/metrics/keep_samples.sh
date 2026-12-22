#!/usr/bin/env bash
# Keeps the samples of one Pages build on the targets branch and pushes it:
#   bash verification/metrics/keep_samples.sh <samples>
# Run it from a checkout of this repository whose origin can be pushed to.
#
# The Targets runs push to the same branch (verification/targets/keep.sh).
# A push that is refused is never forced: the loop takes the new tip and
# adds the samples to it again, so neither loses a line of the other.
set -euo pipefail

samples=$1
here=$(cd "$(dirname "$0")" && pwd)
kept=${KEPT_FOLDER:-${RUNNER_TEMP:-/tmp}/kept-samples}

for attempt in 1 2 3 4 5 6 7 8 9 10; do
  rm -rf "$kept"
  git worktree prune
  git fetch -q --depth 1 origin targets
  git worktree add -q --detach "$kept" FETCH_HEAD
  ruby "$here/keep_samples.rb" "$kept" "$samples"
  git -C "$kept" add generation.jsonl
  if git -C "$kept" diff --cached --quiet; then exit 0; fi
  git -C "$kept" commit -qm "Keep the coverage samples of the Pages build${GITHUB_RUN_ID:+ (Actions run $GITHUB_RUN_ID)}"
  if git -C "$kept" push -q origin HEAD:targets; then exit 0; fi
  # Apart in time, so two jobs that were refused do not meet again.
  sleep $((attempt * 5 + RANDOM % 10))
done
echo "the targets branch refused ten pushes of the samples" >&2
exit 1

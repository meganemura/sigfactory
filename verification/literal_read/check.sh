#!/bin/bash
set -eu
dir=verification/literal_read
mkdir -p tmp
export LEAN_PATH=$(mktemp -d "$PWD/tmp/literal-read.XXXXXX")
lean -DwarningAsError=true -o "$LEAN_PATH/CallerRoots.olean" verification/lean/CallerRoots.lean
for unit in LiteralRead SingleTag Admission Evidence Replay Snapshot Loads SelectorReplay; do
  lean -DwarningAsError=true -o "$LEAN_PATH/$unit.olean" "$dir/$unit.lean"
done
ruby "$dir/lookup.rb"
bundle exec ruby -Itest "$dir/single_runtime.rb"

#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/../../lean"
build=$(mktemp -d)
trap 'rm -f "$build/CoreRuby.olean" "$build/DeriveRbs.olean"; rmdir "$build"' EXIT
export LEAN_PATH="$build"
lean -E hasSorry -o "$build/CoreRuby.olean" CoreRuby.lean
lean -E hasSorry -o "$build/DeriveRbs.olean" DeriveRbs.lean
lean -E hasSorry ../experiments/container_results/Containers.lean

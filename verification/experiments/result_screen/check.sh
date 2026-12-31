#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/../../lean"
build=$(mktemp -d)
trap 'rm -f "$build/CoreRuby.olean"; rmdir "$build"' EXIT
lean -E hasSorry -o "$build/CoreRuby.olean" CoreRuby.lean
LEAN_PATH="$build" lean -E hasSorry ../experiments/result_screen/Screen.lean

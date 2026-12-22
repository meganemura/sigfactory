#!/bin/sh
# Prints the type each checker gave the value of each block, one line a form.
# Run from the checkout with its bundle: sh PATH/run_checkers.sh
export BUNDLE_GEMFILE="$PWD/Gemfile"
cd "$(dirname "$0")/checker" || exit 1
for checker in scarp steep; do
  echo "== $checker"
  bundle exec "$checker" check 2>/dev/null | grep '^lib' | sed 's|^lib.run.rb:||'
done

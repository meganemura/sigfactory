#!/usr/bin/env bash
# Checks what a plain checkout can check under verification/: the layout,
# the counts that may only go down, every test, and every Lean model.
# It finds the tests and the models itself, so a new one adds no line
# here. It goes on after a failure and names every failed step at the
# end, so one run shows all that is wrong.
#
#   check.sh          everything
#   check.sh --fast   what takes seconds and needs no Lean: the layout, the
#                     counts, and the contracts against what ships and each
#                     other
#
# CI runs --fast on a pull request that touches verification/ or what it
# reads most (the verified job of ci.yml), and everything once a day.
set -uo pipefail
cd "$(dirname "$0")"

failed=()
step() {
  "$@" || failed+=("$*")
}

# A new experiment goes into the directory of the behavior it describes;
# README.md lists the directories and the placement rule. This script is
# the one entry point here: a script the pipeline runs, such as the shop
# smoke plan, goes into pipeline/.
# A reader of readers/ knows no stage, no contract, and no report, so it
# loads gems and other readers alone, never a file of another folder.
layout() {
  local flat reaching unlisted status=0
  flat=$(find . -maxdepth 1 -type f \( -name '*.rb' -o -name '*.lean' -o \( -name '*.sh' ! -name check.sh \) \) | sort)
  if [[ -n $flat ]]; then
    printf 'Move these files into an area directory (see verification/README.md):\n%s\n' "$flat" >&2
    status=1
  fi
  reaching=$(grep -ln 'require_relative "\.\./' readers/*.rb 2> /dev/null | sort)
  if [[ -n $reaching ]]; then
    printf 'A reader loads a file outside readers/ (see verification/contracts/README.md#a-reader):\n%s\n' "$reaching" >&2
    status=1
  fi
  # A folder that the README does not name is one nobody can place: it may
  # be in use, or an experiment that ended.
  unlisted=$(git ls-files | sed -n 's|/.*||p' | sort -u | while IFS= read -r folder; do
    grep -qE "^\| \[$folder/\]" README.md || printf '%s/\n' "$folder"
  done)
  if [[ -n $unlisted ]]; then
    printf 'Add a row for these folders to the table of verification/README.md:\n%s\n' "$unlisted" >&2
    status=1
  fi
  return $status
}

# The files of one name under verification/. The checkout of a target is
# another project's code, with tests and Lean files of its own, so the
# search leaves out each submodule that .gitmodules puts under here.
own() { # PATTERN
  local path prune=()
  while read -r path; do
    prune+=(-path "./${path#verification/}" -prune -o)
  done < <(git config --file ../.gitmodules --get-regexp '\.path$' 2> /dev/null | cut -d' ' -f2 | grep '^verification/')
  find . ${prune[@]+"${prune[@]}"} -name "$1" -print | sed 's|^\./||' | sort
}

# Runs the command once a path of the input, several at a time
# (SIGFACTORY_CHECK_JOBS, or one a processor). A run that passes prints
# nothing; one that fails prints all it wrote, and its path is a failed step.
together() {
  local logs path
  logs=$(mktemp -d)
  LOGS="$logs" xargs -P "${SIGFACTORY_CHECK_JOBS:-$(getconf _NPROCESSORS_ONLN)}" -I{} bash -c '
    mkdir -p "$LOGS/$(dirname "$1")"
    "${@:2}" "$1" > "$LOGS/$1" 2>&1 && rm "$LOGS/$1"' _ {} "$@"
  while IFS= read -r path; do
    printf '== %s\n' "$path" >&2
    cat "$logs/$path" >&2
    failed+=("$path")
  done < <(cd "$logs" && find . -type f | sed 's|^\./||' | sort)
  rm -r "$logs"
}

# The folder that a Lean file is compiled into.
compiled() {
  printf '%s/%s' "$build" "$(dirname "$1")"
}

# Where a Lean file reads compiled files from: its own folder first, then
# every other one, since a model may import a contract's.
modules() {
  local folder path
  path=$(compiled "$1")
  while IFS= read -r folder; do
    path+=:$folder
  done < <(find "$build" -name '*.olean' -exec dirname {} + | sort -u)
  printf '%s' "$path"
}

# The file that an import in a Lean file names: the one of its own folder,
# or else the one of another folder. Nothing where the import is Lean's own.
imported() { # FILE NAME
  local beside matches
  beside=$(dirname "$1")/$2.lean
  if [[ -e $beside ]]; then
    printf '%s' "$beside"
  else
    matches=$(grep -E "(^|/)$2\.lean$" <<< "$models" || :)
    if [[ $matches == *$'\n'* ]]; then
      printf 'Ambiguous import %s in %s:\n%s\n' "$2" "$1" "$matches" >&2
      return 1
    fi
    printf '%s' "$matches"
  fi
}

# Compiles a Lean file that another one imports, after the files it
# imports itself.
compile() {
  local name needed
  [[ -e $(compiled "$1")/$(basename "$1" .lean).olean ]] && return 0
  for name in $(sed -n 's/^import \([A-Za-z0-9_]*\) *$/\1/p' "$1"); do
    needed=$(imported "$1" "$name") || return 1
    if [[ -n $needed ]]; then
      compile "$needed" || return 1
    fi
  done
  mkdir -p "$(compiled "$1")"
  LEAN_PATH="$(modules "$1")" lean -E hasSorry -o "$(compiled "$1")/$(basename "$1" .lean).olean" "$1"
}

# A file that none imports. Its compiled file goes to a folder that no
# import reads, for the step `axioms`.
model() {
  mkdir -p "$apart/$(dirname "$1")"
  LEAN_PATH="$(modules "$1")" lean -E hasSorry -o "$apart/${1%.lean}.olean" "$1"
}

# Whether every proof that Lean accepted stands on Lean's usual axioms.
# `lean` ends well for an axiom of the file's own, which proves anything.
axioms() { # FOLDER WHAT
  find "$1" -name '*.olean' -print0 | xargs -0 lean --run lean/Axioms.lean
}

# Prints what failed and ends the run.
finish() { # MESSAGE
  if (( ${#failed[@]} )); then
    printf '\nFailed:\n' >&2
    printf '  %s\n' "${failed[@]}" >&2
    exit 1
  fi
  printf '%s\n' "$1"
}

step layout
# A marker that no reviewed method holds is the weakest premise; their count
# may only go down, and so may the listed methods that have no claim.
step ruby metrics/premises.rb --check
# lib/ is free to change where shared code here names its entries alone.
step ruby metrics/lib_entries.rb --check
step ruby dependencies/method_review.rb check

if [[ ${1:-} == --fast ]]; then
  # What the gem ships is what the contract folders give.
  step bundle exec ruby contracts/shipped_test.rb
  # Two contracts that each pass by themselves can still not stand together.
  step bundle exec ruby contracts/written_once_test.rb
  finish 'Passed: the layout, the counts, and the contracts beside each other'
  exit
fi

# The models of the contracts are built first, several at a time, into a
# folder the tests of the contracts read them from (LeanBuild): a model
# is built once a run however many tests certify with it. Building a
# model checks it, so the step below leaves these out.
lean_kept=$(mktemp -d)
trap 'rm -r "$lean_kept"' EXIT
export SIGFACTORY_LEAN_BUILD=$lean_kept
built=$(bundle exec ruby contracts/lean_build.rb --all) || failed+=("contracts/lean_build.rb --all")
step axioms "$lean_kept" "the models of the contracts"

# Every *_test.rb under verification/ is a test, and each runs in a process
# of its own, as when a person runs the one file. A certificate must fail
# when its subject is taken away, and such a test runs Lean on made-up
# output folders. A test that needs what a plain checkout does not have
# skips by itself: no list of exceptions is kept here.
#
# The gem's own bundle has no Rails, which some tests load. One that loads
# Active Record needs a database adapter that Bundler knows, so it runs in
# the shop's bundle. One that loads Action Controller also asks Steep, so
# it runs in the gem's bundle with the shop's gems on the load path.
export shop=$PWD/../test/fixture/shop/Gemfile
rails=$(BUNDLE_GEMFILE="$shop" bundle exec ruby -e 'puts Gem.loaded_specs.values.flat_map(&:full_require_paths).uniq.join(":")') || failed+=("the bundle of test/fixture/shop")
export rails
tested() { # FILE
  # Rails locates the application's services from its root. Business Shop
  # also needs Grape and PostgreSQL, absent from the SQLite fixture.
  if [[ $1 == business_shop/test/* ]]; then
    (cd business_shop && PATH="${BUSINESS_SHOP_BIN:+$BUSINESS_SHOP_BIN:}$PATH" \
      SHOP_DATABASE=shop_test BUNDLE_GEMFILE="$PWD/Gemfile" bundle exec ruby "${1#business_shop/}")
  elif grep -q '^require "active_record"' "$1"; then
    BUNDLE_GEMFILE="$shop" bundle exec ruby "$1"
  elif grep -q '^require "action_controller"' "$1"; then
    RUBYLIB="$rails" bundle exec ruby "$1"
  else
    bundle exec ruby "$1"
  fi
}
export -f tested
tests=$(own '*_test.rb')
together tested <<< "$tests"

# Every other Lean file under verification/ is checked: the models of
# lean/ and of the other areas. The ones that others import are
# compiled first, and the import lines say which, so no order is kept here.
build=$(mktemp -d)
apart=$(mktemp -d)
trap 'rm -r "$build" "$apart" "$lean_kept"' EXIT
export build apart
export -f compiled modules model
models=$(own '*.lean')
# LeanBuild compiled what a contract's test imports, for that test. Here a
# model of a contract is compiled again only where a file left here reads it,
# since a compile there cannot see what LeanBuild made.
left=$(grep -vxF "$built" <<< "$models")
# Only put the selected files on LEAN_PATH. Compiling every file of a
# matching basename can shadow even an import resolved beside its caller.
needed=()
while IFS=: read -r caller name; do
  path=$(imported "$caller" "$name") || exit 1
  if [[ -n $path ]]; then
    needed+=("$path")
  fi
done < <(grep -HE '^import [A-Za-z0-9_]+ *$' $left | sed 's/:import /:/;s/ *$//' | sort -u)
imports=$(printf '%s\n' "${needed[@]}" | sort -u)
alone=()
while IFS= read -r file; do
  if grep -qsxF "$file" <<< "$imports"; then
    step compile "$file"
  elif ! grep -qsxF "$file" <<< "$built"; then
    alone+=("$file")
  fi
done <<< "$models"
together model < <(printf '%s\n' "${alone[@]}")
step axioms "$build" "the files that others import"
step axioms "$apart" "every other Lean file"

# The conformance model prints its cases, and Ruby answers each as the
# signatures do.
conformance() {
  LEAN_PATH="$(modules lean/Conformance.lean)" lean --run lean/Conformance.lean | ruby signatures/conformance.rb
}
step conformance

finish "Passed: $(wc -l <<< "$tests") tests, $(wc -l <<< "$models") Lean files"

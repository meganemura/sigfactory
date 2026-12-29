# Comparing normal results

This experiment emits no signatures. Use Ruby 4.1.0 with Prism and RBS 4.4.0.
The product baseline is 02354ca4633b1088d00ce3a856940a9016535ad4.
Read the sibling research worktree at 48b1c29fb24f48dc782a9c6b1e026c0fbb12d2f2.
The only further input for inference is ruby/gem_rbs_collection at
4c79a6c51162eb00619eaed6fa65241c0f1c421e. Read its files as data.

## Reproduce

Run from the repository root. Use fresh private directories. Verify the four
gitlinks against verification/targets/APPROVED_APPS.md, then extract the
approved submodule commits into disposable directories. No application code
runs in this step.

~~~sh
set -eu
d=verification/experiments/flow_graph
export CHAIN="$keystone/verification/experiments/table_closure/chain"
export COLLECTION="$collection/gems"
export PRIVATE=$(mktemp -d)
for a in writebook campfire codetriage lobsters; do
  src=verification/targets/$a
  test "$(git -C "$src" rev-parse HEAD)" = "$(git rev-parse HEAD:"$src")"
  mkdir "$PRIVATE/$a"
  git -C "$src" archive HEAD | tar xf - -C "$PRIVATE/$a"
done
patch -d "$PRIVATE/lobsters" -p1 < verification/targets/lobsters.patch
ruby -W0 -Ilib "$d/test.rb"
ruby -W0 -Ilib "$d/run.rb" "$PRIVATE"/{writebook,campfire,codetriage,lobsters} >"$PRIVATE/apps"
ruby "$d/aggregate.rb" "$PRIVATE/apps"
ruby "$d/overlap.rb" "$PRIVATE" writebook campfire codetriage lobsters
ruby -W0 -Ilib "$d/run.rb" test/fixture/shop verification/business_shop \
  ../sigtap ../tydy ../typegap ../sigmold ../nukadoko/ruby ../hegel-ruby >"$PRIVATE/other"
ruby "$d/aggregate.rb" "$PRIVATE/other"
~~~

The six sibling heads, in command order, were adc82bd2, 9a9b50b1, a386d652,
c49bbeab, ea6089f6 and 9ffd42fa. Use the same paths for the earlier blocked.rb
diagnostic. Keep per-project JSON private. A row contains the input directory,
two switches and the three slot families. The aggregate reports population,
readable and determined counts in that order, followed by sole and joint causes
across families. The overlap command counts gains and losses without and with
signatures, newly readable results solved with and without signatures, solved
graph results with some unread syntax, and shared answers with signatures.

## Interpretation

* The baseline is the current translator's value coverage with a common
  experimental solver. The solver has access to the Prism call site in both
  arms so the library switch can work even for external calls. This is not a
  measurement of the product's own solver. Use the three frame, generated
  method and block hypotheses of the existing diagnostic.
* Keep the deduplicated class instance method keys and field queries of
  IvarChecker. Count named formal slots of unique bodies in that population.
  For fields require visible writes in the reach set. For parameters require
  matching visible calls under the same argument binder in both arms.
  Unseen callers and writes are coverage assumptions, never positive evidence.
* A readable result retains the whole value form. A discarded prefix may
  contain an opaque call and still leave a determined normal tail. Conversely
  a perfectly represented send may lack a known receiver. Count these tests
  independently. A block with unknown control effects, hidden return or
  unsupported store never silently supplies a value.
* Chain::Exits lists normal and explicit exits, Chain::Binding matches
  actuals, StatementOrder checks a single dominating assignment and
  Chain::Graph stores every incoming edge. Expression IDs are local to one
  run. A row is a destination, each edge carries a literal, another row ID,
  or a stop. Loads, copies, calls, joins and truth filters share the same
  finite-union solver. A missing producer or cycle blocks the answer.
  A falsey edge can still bound an unknown input to nil or false.
* The library arm reads core and the latest available standard-library and
  collection directories no newer than each locked gem. It unions declaration
  returns without overload selection. It accepts only simple nominal and
  Boolean tags and nil. Interfaces, void, top, Object and untyped never count.
  Lookup uses explicit owners, lexical superclass links and the Object/Kernel
  fallback. It omits arbitrary mixins, aliases and generic instantiation.
  No application signatures, generated answers or runtime values seed any row.
* All counts are conditional. Even a literal method needs the selected body
  and its normal exits to match. Calls require dispatch and constant identity,
  ordinary constructor and guard behavior, and applicable signatures.
  Fields require matching post-initialization storage and complete stores.
  Locals require ordinary scope and no reflective mutation. No claim is made
  for the source translation, the hypotheses or the absence of counterexamples.

## Independent checks

Follow verification/targets/APPROVED_APPS.md for all application commands.
Use an offline disposable container without credentials, one per approved
copy. Keep caches outside the app during generation. Use the app's locked
Ruby and gems, the local product and scarp 0.4.9 in the measurement bundle.
Use the sample database configuration for Lobsters, the CI configuration
and a local test PostgreSQL for CodeTriage. Prepare the database and produce
the comparison inventory in that isolated environment.

~~~sh
export RAILS_ENV=test SIGFACTORY_ALLOW_BOOT=1 DISABLE_BOOTSNAP=1
export SIGFACTORY_CHECKER=scarp PARALLEL_WORKERS=1
bundle exec rails db:schema:load
bundle exec sigfactory init
printf '\nSigfactory.infer_types = true\nSigfactory.check_templates = true\n' >> config/sigfactory.rb
bundle exec sigfactory facts
bundle exec sigfactory rbs
~~~

Copy only the corresponding private prediction map and observe.rb into the
test environment as /tmp/pred.json and /tmp/observe.rb. The application root
must end in /app. Set FLOW_INPUT=/tmp/pred.json and FLOW_OUTPUT=/tmp/hits.json
in the test process. For Minitest use the first command and for RSpec the second.

~~~sh
bundle exec ruby -Itest -r/tmp/observe.rb -e 'Dir["test/{models,unit}/**/*_test.rb"].sort.each { require_relative _1 }'
bundle exec rspec --require /tmp/observe.rb spec/models
~~~

The observer samples arguments on entry and fields and return values at
method return. It skips suspected exception exits and does not inspect
elements, prove coverage, or turn unobserved answers into matches. It
compares runtime ancestors with predicted nominal tags. Check the exit
status and coverage separately. Keep the results.json inventory in
.sigfactory/ under a disposable copy of the same source. From the project
root run the following with the same CHAIN as above.

~~~sh
ruby -W0 -Ilib "$d/compare.rb" "$copy" "$PRIVATE/$a.json" "$hits"
~~~

Each line reports results, fields and parameters. Each group gives the
number determined, product statuses, observed slots and refuted slots.
An absent product key is distinct from an untyped one. Neither comparison
can add or remove any prediction.

Save each comparison to its own file, then run
`ruby "$d/check_totals.rb" "$PRIVATE"/{writebook,campfire,codetriage,lobsters}.comparison`.
The status totals describe the product independently of any refutation.
A failing prediction is a counterexample to using that candidate as-is.
Never install this table. The observer stores class names for mismatches
only, in the private trace. No application values are stored.

For the exact pre-review predictions use commit 6906c145e. The later review
fix resolves relative library class names within their declaring namespace.
To check the effect without changing inputs, run the same command at both
revisions with different private directories, then compare the four maps
per project before interpreting any trace.

The constructor review also honors a class nested directly in its lexical
owner. These two spelling changes preserved the complete aggregate output
and the Rails ranking. For an old trace collected with the updated observer,
`ruby "$d/recheck.rb" old.json new.json hits.json` rechecks the class lists
for changed slots. It stops if a changed slot had unrecorded matches.
The review used this replay for the first three completed comparisons and
ran the fourth on corrected names. For the last two generation environments
the same two switches were set before init, which refreshes facts itself.
The final comparison uses the same enabled product options throughout.

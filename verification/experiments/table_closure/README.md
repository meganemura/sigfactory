# Checking a table of method results

This is a research-only writer. Its files are private inputs to a check, never signature files to install.
The base is 546154b20, Lean 4.36.0, Ruby 4.1.0, RBS 4.4.0 and sigtap adc82bd.
Use disposable archives of the four gitlinks in that base and apply the repository's Lobsters patch once.
Run from the root with the four directories named as in the gitlinks. Never run application code here.
For runtime work follow the approved applications policy in verification/targets.

~~~sh
d=verification/experiments/table_closure
private=$(mktemp -d)
work="$private/proofs"
bash "$d/check.sh" "$work" "$copies"/{writebook,campfire,codetriage,lobsters} >"$private/check.log"
~~~

## Denominators

Each app contributes its sorted app/**/*.rb files as one text, as in the fixture diagnostic.
Run the diagnostic in its own process. It labels unknown reads, takes the three existing library,
generated-method and block assumptions, and replaces unread operations with external ones.
Counts are properties of plans. A variable with no remaining writes also passes the literal filter.
A name known to the translator need not resolve to that method at runtime.

| Application | Variable queries | Literal filter | Result queries | Exact body flag |
|---|---:|---:|---:|---:|
| Writebook | 47 | 1 | 262 | 180 |
| Campfire | 114 | 4 | 522 | 316 |
| CodeTriage | 104 | 11 | 235 | 121 |
| Lobsters | 240 | 62 | 621 | 298 |

Leading variable causes, with sole cause counts in parentheses, then the leading unsupported body forms.
A form is counted once per direct nonempty instance definition in a class. That syntax population differs
from the deduplicated result queries. Several forms can occur in one definition.

| Application | Variable writes | Body forms |
|---|---|---|
| Writebook | known name 24 (22), library 15 (15), parameter 5 (5) | block 33 (29), or 18 (12), and 17 (12) |
| Campfire | library 36 (26), known name 36 (26), unknown 19 (18) | block 84 (73), begin 34 (33), and 32 (26) |
| CodeTriage | known name 35 (30), parameter 30 (30), library 17 (14) | return 35 (20), block 21 (15), or 21 (13) |
| Lobsters | known name 79 (65), library 48 (32), new 26 (13) | return 122 (44), block 116 (68), and 77 (31) |

## What is checked

The experiment varies four switches. The result plan starts with no existing named hypotheses.
Every row depends on the Ruby body and dispatch agreeing with the CoreRuby representation.
In particular, a prefix that exhausts the model cannot justify a Ruby value by vacuity.
The generated proofs quantify over arbitrary omitted prefixes, conditions, argument lists and receivers
where their values do not enter the result. The Ruby translation, method identity and RBS serialization
remain outside the Lean kernel. File offsets identify library obligations without publishing source.

1. A normal execution of each selected Ruby body follows its result expression in the model.
2. At the selected implicit self calls, dispatch still selects one of the checked definitions after evaluating the prefix and arguments.
3. Each tagged predicate site returns true or false on normal completion.
4. Each tagged string conversion returns a String on normal completion.
5. Each tagged integer operation returns an Integer on normal completion.

The last three switches use the explicit name lists in measure.rb, excluding safe navigation,
blocks and names defined by the app. Each occurrence needs review. A name alone is insufficient.
An explicit receiver was rejected after an unrelated library call shared a name with an app method.
The remaining call rule requires every translated definition of the name to give the same result.
The bottom-up solver does not seed recursive cycles. The proof permits cyclic tables.

Closure.lean proves the result for each successful CoreRuby.Eval derivation by induction on that
derivation. The proof uses a checked body at the actual lookup and the induction hypothesis for the
strictly smaller execution of that body. It needs no fuel bound. A write expression returns its RHS.
This does not type subsequent reads or impose any argument type. CoreRuby evaluates arguments but
has no parameter binding in MethodDef. The Shop witness executes a call, a library step and a write.

The RBS fragments use untyped rest arguments only to monitor returns. They are not callable API
proposals. With sigtap adc82bd a Shop method returning a String against Integer passed unnoticed
with the unknown parameter list (?). The two untyped rest parameters expose the violation.
Only count return slots. No interface, void, Object, top or untyped return contributes.

## Reproducing the comparisons

[Results](RESULTS.md) separates the conditional proofs, product deltas and test coverage.
The scripts in entry and fields also work independently in fresh directories.
Do not repeat their pilot generation in the same directory after check.sh.

Use the gitlinks under verification/targets at the base revision. Extract each
pinned tree with git archive in a separate disposable directory. Verify the
revision before extraction. Apply the patch to Lobsters before any measurement.

~~~sh
patch -d "$copies/lobsters" -p1 < verification/targets/lobsters.patch
~~~

For each app use two further disposable copies, one for the product and one
for tests. Follow [the target policy](../../targets/APPROVED_APPS.md).
Run app commands as an unprivileged user in an offline container with no
credentials or host home, with SIGFACTORY_ALLOW_BOOT=1, RAILS_ENV=test,
DISABLE_BOOTSNAP=1 and PARALLEL_WORKERS=1. Run at most two apps concurrently.
Use locked gems from local caches, Ruby 3.4.13 for Writebook and 4.0 for the
others. Prepare the test DB with bundle exec rails db:schema:load. Use the sample
database configuration for Lobsters and the CI configuration with a local
PostgreSQL test instance for CodeTriage. Copy the prepared DB to the product
environment before running tests. Keep dependency caches outside the sources
during measurement. Use the target runner's local sigfactory path and scarp
0.4.9 in the disposable product bundle only.

~~~sh
export SIGFACTORY_CHECKER=scarp
bundle exec sigfactory init
printf '\nSigfactory.infer_types = true\nSigfactory.check_templates = true\n' >> config/sigfactory.rb
bundle exec sigfactory facts
bundle exec sigfactory rbs
~~~

Build the monitor outside the apps. Copy its output alone to sig/closure.rbs
in the test copy. Use a Steepfile target for app with signature directory sig.
Mount sigtap's lib and exe read-only at /sigtap and /tapbin. Collect stdout
and stderr in a private log. A suite can exit unsuccessfully while still
providing observations. Record the suite outcome separately.

~~~sh
ruby "$d/monitor.rb" "$work/out/$app-bool+str+int-true.rbs" "$private/$app.rbs"
~~~

~~~sh
cmd=(bundle exec rails test)
if test "$app" = lobsters; then cmd=(bundle exec rspec --exclude-pattern "${OFFLINE_EXCLUSION:?Supply the reviewed network-dependent spec}"); fi
bundle exec ruby -I/sigtap /tapbin/sigtap run --dir watch --narrow --sample all --json -- "${cmd[@]}"
~~~

Only after measurement, join using the app basename, its product and test directories,
and the captured log. Each destination must be fresh. Keep TSVs, generated
proofs, logs and application signatures private.

~~~sh
ruby -W0 -Ilib "$d/review.rb" "$copies/$app" "$private/$app.tsv" "$product"
ruby "$d/compare.rb" "$work/out" "$product" "$app" "$private/$app-delta" "$log" "$testcopy/watch" > "$private/$app.log"
ruby "$d/entry/compare.rb" "$work/entry" "$app" "$product"
ruby "$d/fields/compare.rb" "$work/fields/$app" "$product"
# Once all four runs have finished
ruby "$d/table.rb" "$private/check.log" "$private"/{writebook,campfire,codetriage,lobsters}.log
~~~

The monitor duplicates each union arm (T | T) to obtain normal return counts
from sigtap's narrow records. monitor.rb parses both spellings and checks the
two arms against the original. A watched call alone can include an exception.
compare.rb checks the monitored spellings, requires all calls sampled, and
checks that every variant is a subset of the full set with identical types.
Only a unique untyped instance result in both the slot ledger and a direct
single-overload signature qualifies for B. Changes are written to a separate
fragment and parsed again. Never install this fragment alongside the original.

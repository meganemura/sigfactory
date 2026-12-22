# Mapping an integer range without a synthetic local

Base d9bd12a6. The earlier generic tail experiment can introduce a
local that an overridden method sees through its block's binding.
Instead use the original Scarp results. With body inference set
SIGFACTORY_CHECKER=scarp and SIGFACTORY_GENERIC_TAIL=range_result.
The latter value keys decisions separately and leaves the generic
source rewrite disabled.

Restrict the projection to a parameterless instance method whose
entire body maps an integer literal range. The receiver must resolve
to Range[Integer] and the checker must identify Enumerable#map alone.
Require exactly one block parameter and one constant-receiver call
whose positional arguments are integer literals or that parameter.
Require unique source-aligned typed records, matching declaration,
concrete argument evidence and a nominal result. Refuse held results,
overload uncertainty, early exits and competing definitions of the
selectors in the checked source. Preserve the original call records.

Run bundle exec ruby -Itest test/range_result_test.rb. The original
syntax parser represents a single block parameter as procarg0. After
including that form the positive case gains Array[Time]. Unknown
input, safe navigation, next, conflicting dispatch, missing argument
evidence, error and duplicate records stay at their original precision
or are held by existing checks. One test passed with ten assertions.

Verify's RangeCertificate (611fba5c) observed 24 matching block results
on the earlier CodeTriage example. It does not establish stable dispatch
for arbitrary ranges or constructors. The rule assumes standard map,
iteration and effective constant and method lookup, including no
unobserved refinements or late changes. One declaration identifier does
not prove the selected overload. The restricted inputs avoid relying
solely on contextual argument types. Keep this experiment disabled.

On the CodeTriage text-only gem copy, run sigfactory rbs and
sigfactory check --frozen --json --no-baseline. Compare to the
4fb62ce1 experiment on the same sources and configuration. Three
rounds changed only available_times_of_day from Array[untyped] to
Array[Time] relative to its off run. Generated files and all 290
method, 103 variable and 76 parameter decisions match the earlier
map_transaction run. The 608 diagnostics match off byte for byte.
Focused Scarp hint and Steep passed. This is one retained refinement,
not an additional slot or an independent Rails boot measurement.

## Effective iteration

Reopening Range with `def each = yield("s")` makes
`(1..5).map { |i| i }` return ["s"] on Ruby. The declaration of
Enumerable#map alone cannot certify the input of a block. Consult
ClosedWorld.core_answers for Range#each, Range#map and Enumerable#map
on the checked texts and discard that evidence when the checker runs
again. A project-wide ban on any definition named each would also
reject CodeTriage's unrelated iterator. All three answers survive on
its application texts. This guard only excludes visible replacements.
It does not certify overload selection or runtime lookup.

The independent boot comparison e1265398 on the preceding dbd3318a
reported the same 1,388 typed calls and 89 diagnostics in both modes.
Only the helper's element changed. That comparison predates this guard.

With the guard the focused test passed 12 assertions, including a
reread after an unrelated iterator and then a Range replacement.
Focused Steep and Scarp hint checks passed. Fresh text-only generation
retained Array[Time] in three rounds and the 608 diagnostic lines
matched the off run byte for byte.

## Positional overload coverage

RangeOverloads.coverage/mapped (9eef9b29) requires at least one
alternative covering the entire actual domain and agreement on the
result across compatible alternatives. A Scarp declaration name
does not identify those alternatives. For the disabled experiment,
load a single Steep target with its local signatures and require a
current builder. Rebuild on the next Scarp check. Unknown or multiple
targets are not evidence. The projection accepts only non-generic
fixed or optional positional slots. A covering alternative requires
Integer, Numeric or a union containing one of them at every supplied
position, without required keywords or a required block. Even an
alternative with incompatible parameter types of the same arity must
agree on the nominal result. Reject rest and trailing parameters.

The two focused tests passed 21 assertions. A local signature with
opposing results is refused in both orders. A required keyword and
a String-only alternative cannot supply the witness. Time.utc accepts
six integer positions in the loaded signatures. Eight positions are
outside that coverage even when the runtime accepts the call. This
does not infer an exception. The experiment still assumes that both
checkers see equivalent environments and the contracts describe
the effective runtime methods. Those assumptions have no general proof.

Focused Steep and Scarp hint checks passed. CodeTriage text-only
generation retained the same files as 522cd780 in three rounds.
All 608 frozen diagnostic lines matched the off run byte for byte.
Loading the extra signature environment can cost time and memory.
Measure that cost before any consideration of enabling this rule.

## Reusing a checked project

Verify reported a stale result when a direct caller reused the project
after adding a competing Time.at overload. On 6c2a95d4 the regression
test retained Array[Time] after adding an alternative returning String.
The calls document had bypassed the input digest. The workspace already
requests a reread after writing signatures. No stale output from the
ordinary CLI was demonstrated.

In range_result mode validate the digest once at the results boundary.
The inner file walk continues to share that snapshot. A new check
invalidates the iteration evidence. When this evidence is absent the
next range query also drops the cached definition names and reloads
the signature environment as needed. This includes a recheck performed
with the experiment off.

The focused suite passed 27 assertions, including direct reuse, the
workspace reread sequence and a mode change. The conflicting overload
withholds the element and removing it restores Time. This is a cache
correction in a disabled experiment. No new type slots are expected.

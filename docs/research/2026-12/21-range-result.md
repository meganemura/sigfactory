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

# From a checked result to a field

A separate pilot asks whether typed return values can type a stored value. It uses a stricter scope
than the method-result experiment. An app-wide instance variable name has to have one direct
writing class, and each assignment must have a literal or a tagged protocol call as its right side.
The proposed RBS field always admits the initial nil. A field with only nil writes stays out.

## What the proof covers

[Fields.lean](Fields.lean) uses the result theorem from [Closure.lean](../Closure.lean) with an empty
application call table. It discharges every accepted RHS through a local check. The recursive
`Safe` predicate visits both branches, loop bodies, receivers, arguments, blocks, nested assignments
and deferred singleton definitions. It rejects `havocAt`. Ordinary havoc exhausts evaluation.
The proof follows `CoreRuby.Eval`, `EvalList` and `EvalOpt` by mutual induction and handles changes to
method tables from alias and singleton definitions. It claims no type for reads after an unmodeled
change.

`preserved` proves safety of the resulting heap and the newly installed methods. `read_after`
takes an arbitrary completed prefix followed by an actual field read and proves the read is nil
or accepted by the declared primitive result spelling. The Shop witness has all the premises
at once. It reads nil, lets a library allocate a new object while returning an integer, writes that
integer and reads it back. The external frame places no fixed-domain restriction on allocation.

The pilot has three external obligations.

1. Every relevant Ruby store is represented by a checked CoreRuby store on the right owner, starting with nil or checked initialization.
2. An external step leaves method tables unchanged and each tracked field unchanged or nil, including on new objects.
3. Each tagged normal return fits the primitive protocol assigned at its site.

The pilot generates individual store proofs, with arbitrary safe receiver and argument expressions.
They do not by themselves prove that a Ruby program has no other stores, that its entry satisfies
`Ready`, or that all external effects respect the boundary. The source scan is deliberately separate
from the kernel proof. No value from a run selects a type.

## Static counts

The base and app revisions follow [the parent experiment](../README.md). For each app the denominator
is the number of distinct variable **names** with a direct assignment in app/**/*.rb. These are
different units from owner and variable pairs in the translator. Vetoes are disjoint and taken in
order. The first includes syntactically named writers and compound assignments. The second includes
multiple owners, modules, blocks and unresolved scopes. The third includes unsupported right sides.
The last two columns count RBS declarations written and parsed back with identical owner, name and
type. Both depend on store coverage and the external frame.

| App | Names | Writer | Owner | RHS | Literal | All protocols |
|---|---:|---:|---:|---:|---:|---:|
| Writebook | 36 | 1 | 11 | 23 | 1 | 1 |
| Campfire | 64 | 12 | 14 | 37 | 0 | 1 |
| CodeTriage | 64 | 6 | 7 | 48 | 2 | 3 |
| Lobsters | 117 | 6 | 35 | 72 | 3 | 4 |
| Total | 281 | 25 | 67 | 180 | 6 | 9 |

Seventeen literal stores account for the first six fields. Five additional stores give three
more fields. The string protocol adds one field in Campfire, the boolean protocol adds one in
CodeTriage and the integer protocol adds one in Lobsters. These increments are independent
across all eight combinations. The script writes all eight variants from the same source.

The human review list has nine field coverage questions across 22 writes, nine external frame
questions about the same names, and five protocol checks. The checker rejects 272 names before
review. It proves none of those 23 remaining questions from the application or library source.
Each remains on the application list until a library fact is checked against its source.
[shop.rb](shop.rb) shows a computed writer and a library mutating the object. Named local
writers are vetoed, while both hidden cases need the external review. For the protocol counterexample
an enumerator of unknown size returns nil for `size`. The nilable field permits that nil, but an
endless range can also return a Float for `size`, violating the field itself.

This is an upper bound within the pilot. No claim of runtime coverage follows from the store proofs.
Do not add these fields to a result-only runtime comparison.

## Reproduce

From the repository root, use the same copied sources and Lean build directory as the parent.
The output directory will contain private identifiers. Publish only the aggregate counts.

~~~sh
set -e
d=verification/experiments/table_closure/fields
export LEAN_PATH="$work"
(cd "$d" && lean -o "$LEAN_PATH/Fields.olean" Fields.lean)
ruby "$d/shop.rb"
ruby "$d/pilot.rb" "$work/fields" "$copies"/{writebook,campfire,codetriage,lobsters}
for proof in "$work"/fields/*/Stores.lean; do lean "$proof"; done
ruby "$d/compare.rb" "$work/fields/$app" "$product"
~~~

The optional compare step uses a completed product run with inference enabled. It joins exact
owner and variable name pairs against the product's results after excluding database-only owners,
and excludes ambiguous, absent and interface-only rows from gains.

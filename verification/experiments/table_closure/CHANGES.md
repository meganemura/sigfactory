# Can a type find a broken caller?

These probes ask what a developer would learn before running a test. They
use the source and product versions in [Results](RESULTS.md) and scarp 0.4.9.
All changed Ruby inputs are synthetic files for static checking. Never load or
execute them. A deliberately wrong change is counted only at its expected
line. No type comes from a test observation.

## From repeated reasons to review work

Run `ruby "$d/reasons.rb" "$writebook_product" "$campfire_product"`.
The index requires identical reason text and one existing source location.
It excludes interface-only slots. There is no fallback to name matching.

| App | Untyped | In repeated groups | Groups | Single located | Other |
|---|---:|---:|---:|---:|---:|
| Writebook | 425 | 32 | 13 | 272 | 121 |
| Campfire | 1,142 | 205 | 57 | 681 | 256 |

One Campfire reason occurs on 51 fields. Both an unresolved render and a
possible module write remain. Solving the render alone earns zero credit.
Even the largest 20 repeated groups cover only 124 slots here. Counting
a diagnostic group as one accepted premise would hide independent risks.

## Measuring the impact of a return

On a fresh offline copy, extend the generated Steepfile check paths to
app, lib and test for a raw scarp comparison. Keep all other configuration
fixed. This is a controlled comparison of the same files. Raw diagnostics
include unrelated noise from using a joint target without test helpers.
They do not measure the user-facing findings of sigfactory check.

~~~sh
bundle exec scarp check --jobs=1 --format=json --calls --output=base.json
~~~

In the private output directory create a second signature tree with
`ruby "$d/overlay.rb" sig "$delta/changes.rbs" proposed`. Adjust both signature
paths in a second Steepfile to use proposed. Run the same command with
`--steepfile=Proposed --output=after.json`. Check the output even when scarp
exits 1 because of diagnostics. Use the same input files and run
`ruby "$d/call_sites.rb" base.json after.json . probes` with an unused probes
directory. The optional fourth argument generates the String experiment
only. Repeat both scans with check paths restricted to probes.

In Campfire all 350 Ruby files retained their original diagnostics. Six app
calls acquired a String result, all from one of the five changed methods.
Zero test call results changed. All six uses were checked with a valid
upcase call and an invalid positive? call. The original signatures detected
0/6 invalid calls, the proposed signatures 6/6. Neither flagged a valid edit.
These are six correlated probes of one promise. They are not six independent
contracts. For Rails 439aad5ac9b0, activestorage/app/models/active_storage
contains attachment.rb:50 (delegation), blob.rb:227-229 (construction) and
filename.rb:69-77 (sanitization and conversion). Receiver identity, stored
values, Ruby String operations and later replacement still require evidence.

## Two ends of a keyword argument

Writebook has four constructor inputs sharing a keyword splat. Read the
normalizer and the constructor before proposing a record. The normalizer
filters nil, constructs a nonempty list of normalized strings and a path
string, and supplies a nullable string list. The transfer assumes ordinary
collection and conversion behavior, no mutation before use, and no
unlisted constructor arguments from other callers. Neither a matching
method name nor a successful type check establishes those assumptions.

In a private JSON file supply file (relative RBS path), owner (absolute
class name), producer (singleton method) and fields (keyword to type).
See record_test.rb for the Shop format. Run
`ruby "$d/record.rb" sig plan.json "$mode" "$mode"` separately for producer,
constructor and both. Compare each tree as above. On two checker-only
copies, append upcase or positive? to a String parameter use in the
constructor. Keep the other code fixed.

| Promises | New parameter types | Missing-key report | Invalid use detected | Extra reports on valid use |
|---|---:|---:|---:|---:|
| None | 0 | 1 | 0 | 0 |
| Producer record | 0 | 0 | 0 | 0 |
| Constructor | 4 | 1 | 1 | 0 |
| Both | 4 | 0 | 1 | 0 |

The producer already returned a nullable hash. Its refinement counts as no
new slot. Two unrelated raw diagnostics remained in all four runs. The
checker selected the empty tuple overload of Array on an untyped value.
The product has a separate WrappedLists pass. These raw reports cannot be
classified as product defects from this comparison alone.

## Shop controls

After check.sh, set LEAN_PATH to the proof directory and SCARP to the locked
executable. Run from the project root.

~~~sh
LEAN_PATH="$work" ruby -W0 -Ilib "$d/change_test.rb"
ruby "$d/record_test.rb"
~~~

The first control keeps the caller fixed and changes the body. It checks
each generated row in Lean and requires exactly one diagnostic on the
broken test line. The second checks all four promise combinations.

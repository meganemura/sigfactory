# Fixed positional arguments at entry

This is a separate upper-bound experiment, excluded from the recommendation and its runtime counts.
The additional premise is **every invocation of the selected private method has a positional argument
list represented by one of the retained direct calls**. The mapping from Prism literals and Ruby
argument order to CoreRuby remains a translation boundary.

## What the kernel checks

`Entry.checked_calls` takes a nonempty finite table of argument lists, a column whose entries are
all the same primitive literal tag, and an equality between the rendered tag and the spelling read
back from RBS. Under the coverage premise, every completed CoreRuby `EvalList` for an entry
delivers a value of that RBS type at the stated position. Induction on the position handles the
state left by each previous argument. The untouched cells are universally quantified expressions.
The coverage premise names expressions, never the values they should return.

The Shop witness gives a two-argument call, with an instance-variable write before the String
argument, a matching list evaluation and a complete `Eval.callSelf`. Both the table check and
coverage hold together. The kernel reports `propext` for the theorem and `propext, Quot.sound` for
the witness. No result of an observed test enters a certificate.

`Entry.from_results` additionally transports an arbitrary local `Checks` proof through
`EvalList`. It extracts the state after evaluating the exact prefix of the argument list.
The prefix and the selected expression must preserve lookup where the result proof needs it.
`Shop.producer` supplies the checked return value of `buy` as an argument of type `bool`. This
extra case concerns the power of the proof. The static counts below use only literal arguments.

CoreRuby's `MethodDef` stores a name and a body. The argument values in `callSelf` and `callRecv`
are not bound in the body. This proves an input property at entry only. It does not type a read
of the local parameter or justify a method result that forwards it.

## Static pilot

At 546154b20 the denominator is the number of required positional parameters in bare instance
definitions directly inside classes in `app/**/*.rb`, before the filters below. Only declarations
made entirely of ordinary required positional parameters qualify. This is a narrower population
than all parameters in product output. The four-app counts below use the pinned sources and the
repository's Lobsters patch.

| App | Positions | Without coverage | With coverage | Methods to review | Calls to review |
|---|---:|---:|---:|---:|---:|
| Writebook | 47 | 0 | 0 | 0 | 0 |
| Campfire | 163 | 0 | 1 | 1 | 2 |
| CodeTriage | 48 | 0 | 1 | 1 | 3 |
| Lobsters | 164 | 0 | 0 | 0 | 0 |
| Total | 422 | 0 | 2 | 2 | 5 |

The two conditional String positions are actual RBS fragments written, parsed back and checked
in Lean. This caps the possible new product positions at two. Missing rows, interfaces, unrelated
classes and unknown sibling arguments never count. The 420 rejected positions have these first
rejection reasons. These are exclusive filters, so the order matters.

| Filter | Positions excluded |
|---|---:|
| Different or unresolved receiver context | 133 |
| Another definition with the same name | 112 |
| Unknown or mixed values across sites | 72 |
| Unsupported method or call shape | 50 |
| Name used as a String or Symbol | 22 |
| No explicit private marker | 16 |
| No call | 15 |

The pilot accepts ordinary implicit or explicit self calls in instance methods of the same
lexical owner, with fixed arity and no block or argument expansion. It drops a whole app's
remaining candidates on a computed target of `send`, `__send__`, `method` or `instance_method`.
This found five such sites in Writebook and four in Lobsters, both already at zero.
Privacy is a syntactic filter. A reviewer must check the two methods and their five sites,
including callbacks, aliases, external callers and indirect dispatch. These are seven
application obligations and zero additional library contracts. The tool cannot prove the
absence of callers outside the scanned source.

The counterexample in `shop.rb` gives a private method called with Strings in its application.
An external `Shop.new.send(%w[am ount].join, 7)` bypasses visibility and supplies an Integer.
The guard rejects that send if in the input, and misses it outside the input. There is no basis
to enable this filter by default for an extra two positions at most.

## Reproduction

First run the parent experiment's `check.sh` from the repository root with its output at
`$work`. Keep the output private. Set `$copies` to the directory containing the four disposable
source copies. These scripts read source and private artifacts only.

~~~sh
set -e
d=verification/experiments/table_closure/entry
export LEAN_PATH="$(cd "$work" && pwd)"
(cd "$d" && lean -o "$LEAN_PATH/Entry.olean" Entry.lean)
ruby "$d/shop.rb"
ruby "$d/pilot.rb" "$work/entry" "$copies"/{writebook,campfire,codetriage,lobsters}
for file in "$work"/entry/*.lean; do lean "$file"; done
~~~

For a product copy with full inference already completed, compare the exact instance method,
owner and parameter names with `ruby "$d/compare.rb" "$work/entry" "$app" "$product"`.
Use only generated results from the same source revision.

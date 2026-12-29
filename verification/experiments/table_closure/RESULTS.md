# Conditional return types on four pinned applications

Use the [reproduction instructions](README.md). The source revisions are Writebook
45422f2d, Campfire 8a58768a, CodeTriage b1041cb9 and Lobsters 264d5897 with
the single target patch. The unit of A is an emitted return in the experimental
proof path. B counts actual replacements of existing untyped product returns.
A and B overlap. Neither includes a parameter or variable. The writer renders
only bool, nil, Integer, String and Symbol, so no class-name extension of the
existing emitter is credited.

## Where the proof stops

The four source plans retained the value form of 915 of 1,640 result queries.
The diagnostic literal filter admitted 78 of 505 variable queries. The
[per-app rankings](README.md#denominators) distinguish sole blockers from
overlapping ones. After enabling all four optional rules the descending
solver stopped at exactly the same 145 results as the ascending solver.
Starting with all five tags for every eligible call name gained zero rows
from cycles. This ceiling depends on the current model, chosen protocols,
name agreement, input and output filters. It says nothing about a richer
language or a different checker.

| Application | Remaining | Unknown or unrenderable | Unmodeled operation | Explicit receiver | Shape or identity |
|---|---:|---:|---:|---:|---:|
| Writebook | 231 | 118 (117) | 58 (52) | 35 (35) | 6 (6) |
| Campfire | 474 | 256 (254) | 117 (109) | 54 (53) | 23 (23) |
| CodeTriage | 215 | 122 (121) | 33 (33) | 36 (35) | 19 (19) |
| Lobsters | 575 | 368 (368) | 120 (118) | 59 (58) | 22 (22) |

Parentheses give sole causes. Lesser causes include rejected callees, missing
local definitions, disagreements across branches and field reads. The full
breakdown is in ceiling.rb output. A broader promise about dispatch alone
cannot recover a value expression the translator already discarded.

## Proof and review boundary

The common premise is faithful execution of the selected body. With this
premise withdrawn there are zero claims about Ruby executions. With this
premise alone there are 73 returns. The other 72 require at least one
additional promise. No app result is an unconditional Ruby theorem.
For a normal Eval derivation, all_results in Prune.lean uses a post-fixed
table, Lookup, Library, a checked row, rendering, Frame and an initial
invariant. A smaller body derivation justifies a recursive edge. External
effects can allocate. There is no general no-allocation assumption.
Shop.table_witness exhibits a nonempty table, lookup, all three protocols
and a successful execution together. The generated examples check row
shapes under contracts. They do not prove the Ruby frontend, the inventory
or actual app executions in Lean.

| Premise | Counterexample in counterexamples.rb | Automatic filter | Residual app reviews |
|---|---|---|---:|
| Body correspondence | singleton replacement returns false | reject invalid inputs and ambiguous rows, compare boot locations | 145 |
| Dispatch | prepend changes a price to a string | reject nonlocal, explicit and disagreeing definitions | 1 |
| Predicate | empty? returns nil | 954 tagged, 895 unused | 59 |
| String | to_s returns an integer | 36 tagged, 32 unused | 4 |
| Integer | Enumerator size returns nil | 44 tagged, 36 unused | 8 |

A review is a body, a distinct dispatch name or a retained protocol site.
There are 217 obligations at full strength. Filtering 963 unused occurrences
removes work without validating those calls. A boot snapshot can catch a
displaced definition at that instant. Later replacement, singleton methods
and unknown receiver behavior need review. The protocol sites are charged
to app review because receiver identity is unresolved. Zero Ruby or gem
contracts were independently verified or charged as reusable facts.
A passing sample does not discharge any premise.

guards_test.rb exercises four translation hazards found during review, including
safe-navigation assignment, data sections, generated readers sharing a name
and wrapped replacement definitions. These were fixed before measurement.
The five deliberate violations above are outside the premises.

## Separate experiments

The [field study](fields/README.md) counts 6 literal-only fields and 9 with
protocols among 281 direct names. The [entry study](entry/README.md) finds
2 of 422 positional parameters. The private-entry and field-preservation
hypotheses differ from the return hypotheses. These studies have their own
Shop witnesses and are excluded from the recommendation and runtime totals.

## All combinations

Each app cell gives A/B. Seen counts distinct methods returning normally.
Wrong counts distinct methods with a return mismatch. Reviews include each
selected body and each retained protocol site or dispatch name. The first
premise is common to every row. Without it all Ruby claims are withdrawn.

| Extra premises | writebook | campfire | codetriage | lobsters | Total A/B | Seen A/B | Wrong A | Reviews |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| none | 13/0 | 27/0 | 5/0 | 28/0 | 73/0 | 51/0 | 0 | 73 |
| bool | 26/0 | 45/4 | 19/1 | 42/4 | 132/9 | 101/9 | 0 | 191 |
| str | 15/0 | 29/1 | 5/0 | 28/0 | 77/1 | 55/1 | 0 | 81 |
| int | 16/0 | 27/0 | 6/0 | 32/0 | 81/0 | 59/0 | 0 | 89 |
| dispatch | 13/0 | 28/0 | 5/0 | 28/0 | 74/0 | 51/0 | 0 | 75 |
| bool + str | 28/0 | 47/5 | 19/1 | 42/4 | 136/10 | 105/10 | 0 | 199 |
| bool + int | 29/0 | 45/4 | 20/1 | 46/4 | 140/9 | 109/9 | 0 | 207 |
| bool + dispatch | 26/0 | 46/4 | 19/1 | 42/4 | 133/9 | 101/9 | 0 | 193 |
| str + int | 18/0 | 29/1 | 6/0 | 32/0 | 85/1 | 63/1 | 0 | 97 |
| str + dispatch | 15/0 | 30/1 | 5/0 | 28/0 | 78/1 | 55/1 | 0 | 83 |
| int + dispatch | 16/0 | 28/0 | 6/0 | 32/0 | 82/0 | 59/0 | 0 | 91 |
| bool + str + int | 31/0 | 47/5 | 20/1 | 46/4 | 144/10 | 113/10 | 0 | 215 |
| bool + str + dispatch | 28/0 | 48/5 | 19/1 | 42/4 | 137/10 | 105/10 | 0 | 201 |
| bool + int + dispatch | 29/0 | 46/4 | 20/1 | 46/4 | 141/9 | 109/9 | 0 | 209 |
| str + int + dispatch | 18/0 | 30/1 | 6/0 | 32/0 | 86/1 | 63/1 | 0 | 99 |
| bool + str + int + dispatch | 31/0 | 48/5 | 20/1 | 46/4 | 145/10 | 113/10 | 0 | 217 |

| Product baseline | All slots | Untyped | Untyped results / results | Interface | Void | Normal returns | Methods seen | B seen |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Writebook | 1660 | 425 | 174/1142 | 61 | 87 | 3254 | 30/31 | 0/0 |
| Campfire | 3452 | 1142 | 498/2328 | 143 | 146 | 7161 | 37/48 | 5/5 |
| CodeTriage | 774 | 294 | 106/389 | 41 | 41 | 178 | 11/20 | 1/1 |
| Lobsters | 2274 | 843 | 366/1330 | 184 | 120 | 6916 | 35/46 | 4/4 |
| Total | 8160 | 2704 | 1144/5189 | 429 | 394 | 17509 | 113/145 | 10/10 |

These are Slots.without_db counts on the pinned build, excluding interface
and void from untyped. The CLI summary uses a different population. The
candidate intersection with the slot ledger and the actual rewrites agreed
in all 64 comparisons. All 145 locations matched their boot snapshots.
There were no return mismatches. The full set has 32 unobserved results.
Writebook ran 582 tests, 2 skipped. Campfire ran 902 with 11 failures,
11 errors and 2 skips. CodeTriage ran 222 with 1 failure and 2 errors.
Lobsters ran 1,024 examples with zero failures after excluding the CSS
spec that requires network access at load time. These are partial traces.
No suite success is inferred from the absence of mismatches.

## Decision

| Experiment | A fields | A results | A arguments | B written | Reviews | Wrong / seen | Proof scope |
|---|---:|---:|---:|---:|---:|---|---|
| Common only | 0 | 73 | 0 | 0 | 73 | 0/51 | Conditional result |
| Predicates | 0 | 132 | 0 | 9 | 191 | 0/101 | Conditional result |
| Predicates and strings | 0 | 136 | 0 | 10 | 199 | 0/105 | Conditional result |
| All | 0 | 145 | 0 | 10 | 217 | 0/113 | Conditional table |
| Independent field pilot | 9 | 0 | 0 | Unmeasured | 23 | Unobserved | Store preservation |
| Independent entry pilot | 0 | 0 | 2 | Unmeasured | 7 | Unobserved | Argument transfer |

Keep only **predicates and strings** as an opt-in research candidate.
They retain all ten new returns with 18 fewer obligations than the maximum.
The proof uses the common premise, 59 predicate sites and four string sites.
No implicit-call or integer contract is needed. Leave the feature disabled.
The field pilot matched three untyped slots and the entry pilot matched
zero. Neither measured a product replacement with runtime validation.
The [caller experiments](CHANGES.md) explain why ten new slots alone are
a poor measure of protection against an application change.

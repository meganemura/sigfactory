# From proof to generated Ruby signatures

[Review behavior, not code.](behavioral-review.md) Let machines prove what stays the same. Let humans decide what should change.

Verified Inference asks which values can reach a method boundary. Verified Changes asks which observations of those values survive an edit, on which inputs, and what callers can see. Both need the same definitions of truth, evaluation order, dispatch and effects. A checked return type alone cannot authorize a merge. Behavioral Diff should expose changed observations and unknowns. Verified Merge remains a goal subject to explicit acceptance policy.

## Transfer inventory, 2026-12-21

Baseline gem 67ed36ff. Paths under verification/ are proof or experiment entry points. Gem components live in lib/sigfactory/. This is a rule-family inventory. “Unknown” means no paired production coverage result established here. A gate can raise confidence while reducing coverage.

| Rule family | Lean evidence | Gem path | Connection to actual output | Measured gain and next gap |
| --- | --- | --- | --- | --- |
| Contract selection, withdrawal, overloads, record interfaces | lean/{Candidates,Withdrawal,Emission,RegistryArguments,RecordEmission} | contracts, registry, signatures | metrics/verified_rbs.rb compares emitted signatures and produces method evidence | Verified counts available on matching runs. Incremental type gain unknown. Track failed and missing evidence separately. |
| Constructor binding, defaults and forwarding | lean/{ArgumentBinding,NewBinding}, experiments/method_ast/{Dependent,Forward} | inputs and call shape rules | Constructor witnesses and generated constructor checks cover subsets | Historical argument slots in [plan 6](plan-6-inference.md). Need per-method evidence across all callers. |
| Core values, assignments and ivars | lean/CoreRuby, CoreRubyCheck | core_ivar, core_results | Optional external checkers can withdraw results | Unknown. Measure refusals and retain only justified writes. |
| Local, literal, branch and early results | lean/{LocalReturn,LiteralMethod,BranchReturn}, experiments/method_ast/Branch | results and workspace rounds | returns/ certificates for selected cases. No general equivalence to rounds | Unknown. Match checked normal exits to emitted keys. |
| Nullable returns, truthiness and fallback | experiments/method_ast/{NilGuard,Truthiness,FallbackJoin} | guarded, Results.truthy and opt-in MemoEnds | Related operations. The expression proofs alone do not certify memoized methods | First transfer below. Check old field and RHS independently. |
| Reader, helper and inter-method propagation | experiments/method_ast/{GeneratedReader,ScalarReader,MethodInput} | workspace, results, inputs | Conditional reader and caller witnesses | Unknown. Pin method lookup, aliases and input closure. |
| Database, finder and callback entry | experiments/method_ast/{Columns,FinderCallback,EffectiveRoutes,FinderDispatch} on research/finder-dispatch | registry and route_reach have related rules | Experimental replay only | Unknown. Require current routes, callbacks, dispatch and persistence evidence. |
| Behavioral comparisons, ownership and invalidation | experiments/method_ast/{BehavioralDiff,Owned,Super} | No automatic merge decision | Synthetic edits and conditional observations | No type gain claimed. Reuse evidence only within its dependency boundary. |

## How to promote a rule

1. Pin app and generator revisions, Ruby, dependencies, flags and checked files. Classify missing returns from results.json and emitted RBS. Use slots.rb for causes and untyped_roots.rb for call roots. Count distinct methods separately from reads, parameters and fields.
2. Rank by observed uncovered methods and calls, transferable proof and removable assumptions. Record losses too. A syntactic match is only an upper bound.
3. Prove the semantic rule, test counterexamples and compare the gem decision and parsed emitted RBS. Keep unsupported cases unknown. Use separate caches for baseline and candidate.
4. Reuse Sigfactory::Stats for each of Lobsters, CodeTriage, Campfire and Writebook. Keep denominators and missing reasons. No single composite score.
5. Track the implementation, paired measurements, matching certificate and review before proposing a default change. Repeat from the remaining refusals. Switch research lines as the evidence warrants.

| Metric | Numerator and denominator |
| --- | --- |
| Type Coverage | Distinct checked application methods with non-untyped return / all defined methods in scope. A typed return may have untyped inputs. |
| Call Coverage | Sum typed calls / sum all calls including errors across checked files. Mark partial runs incomplete. |
| Verified Coverage | Verified methods / all generated methods including skeletons, using matching application and generator evidence. Missing or stale evidence is unavailable. |
| Trusted Assumptions | List the unproved facts per rule, how to invalidate each and which were discharged. No percentage. |

## First transfer candidate

The existing SIGFACTORY_IVAR_MEMO switch reaches Results.memo_type through MemoEnds and Workspace. On the four pinned app trees the scanner finds 11, 16, 12 and 5 method endings respectively. These 44 occurrences may already have signatures. They do not establish 44 gains. The first comparison targets this switch because the production path exists and the same truthiness rule governs fallback edits.

Open work for replication

- Produce paired gem outputs with types_from_bodies enabled and only the memo switch varied. Preserve results.json, generated RBS, checked file list, call counts and evidence identity privately. Report aggregate gained, lost and changed keys.
- Check one terminal memo at a time. Reject unmatched overloads, unknown previous values, early returns and unmodeled writes. Include false and nil as separate fallback cases.
- Compare the same observations before and after replacing a memo with an ordinary fallback. A matching result alone says nothing about the next field read.

## First paired check

Run `bundle exec ruby verification/inference/memo_result_test.rb`. Two fresh Shop copies differ only in SIGFACTORY_IVAR_MEMO. On the three methods of the added MemoBox class, Stats.type_coverage moves from 1/3 to 3/3. The generated returns change from untyped to bool and Integer | String. Neither a whole-Shop gain nor an application estimate follows from this fixture. Call and Verified Coverage are unavailable for this comparison.

MemoResult.sound reuses Truthiness.orElse. It checks that the emitted arms contain all truthy prior arms and all possible fallback arms, including false. The adapter parses emitted RBS, checks the field and return against Results.memo_type and instantiates Lean for the two literal writes. Losing the previously stored integer fails. This checks normal expression results. It assumes the field upper bound covers every prior value except an absent field, faithful Prism and RBS extraction, standard literal types and no other exits. No change to the default switch or published verified numerator.

Run `bundle exec ruby verification/inference/memo_result.rb ROOT...` with the four pinned roots. The following are syntax counts before any filtering by untyped results. Type, Call and Verified Coverage each remain unavailable for all four until paired outputs exist. A dash in a gain report must never stand for measured zero.

| Target | Revision | Endings | Simple literal | Call RHS | Other RHS | Context outside adapter |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Lobsters | 264d589 | 11 | 0 | 6 | 2 | 3 |
| CodeTriage | b1041cb | 16 | 0 | 10 | 2 | 4 |
| Campfire | 8a58768 | 12 | 0 | 11 | 1 | 0 |
| Writebook | 45422f2 | 5 | 0 | 5 | 0 | 0 |

The literal adapter reaches none of the observed methods. Prioritize the 32 calls. Bind the checker write to the exact call site, then distinguish a trusted callee return from one established by a reusable witness. A checker type alone must not increase Verified Coverage.

## Constructor-valued memos

Run `bundle exec ruby verification/inference/memo_constructor_test.rb` and
`bundle exec ruby verification/inference/memo_constructor.rb ROOT...`.
The largest call selector group is new (8 of 32). All eight use direct
constant paths with no other direct field write found in the same file
(0, 4, 3, 1). This filter does not establish write closure or identify
which methods are untyped in the baseline.

For the added Shop method the switch changed an untyped return to
::MemoItem. The adapter reads the Workspace.memos assignment stream,
requires a unique matching path, line and field, checks owner, enclosing
method and instance side, then compares the write type with the expected
constant, emitted field and parsed method return. A mismatched or duplicate
record refuses the certificate. Run identity and final-round selection
remain harness responsibilities.

MemoConstructor.emitted proves the return tag for any number of prior
completed memo calls starting with an absent field. Assume correct constant
resolution, ordinary Class#new returning that model on normal completion,
no conflicting writes (including aliases, argument evaluation, callbacks
or reentry) and faithful extraction. The trace checks agreement without
proving those assumptions. Changing ||= to || preserves the immediate
result with equal inputs but can change a subsequent field read.
MemoConstructor.nextRead characterizes when the stored value equals
the old value. No full application coverage metric changes here.

## Checking the write boundary

Run `bundle exec ruby verification/inference/memo_writes.rb ROOT...`.
Start with the same app/ candidates, then inspect app/ and lib/ together.
Reuse Workspace.variable_sets for reflective writes. Add direct writes,
assignment targets and attribute macros. Group by field spelling across
owners, so unrelated classes can block a candidate. Unknown targets
block every field. Direct nil resets are allowed in the history model.

| App | Candidates | Other direct write | Dynamic target | No observed blocker |
| --- | ---: | ---: | ---: | ---: |
| Lobsters | 0 | 0 | 0 | 0 |
| CodeTriage | 4 | 2 | 0 | 2 |
| Campfire | 3 | 2 | 3 | 0 |
| Writebook | 1 | 0 | 1 | 0 |

Reasons overlap. The two survivors still require runtime and generation
evidence. Metrics remain unavailable. MemoWrites.exact proves necessity
and sufficiency for the abstract histories where a foreign write may
store any value, including a truthy string. An unknown writer can be
benign in Ruby. Extraction completeness, receiver scope, external code,
constructor behavior and stable dispatch remain assumptions.

Run memo_writes_test.rb and memo_constructor_test.rb under bundle.
The latter applies the additional gate to the generated Shop signature
and inserts a setter in another file as a negative control. No runtime
gem policy changes. Next distinguish unrelated owners using explicit
receiver evidence, preserving refusal for ambiguous receiver sets.

## Disjoint receiver evidence

Run `ruby verification/inference/memo_receivers.rb ROOT...` on the same
roots. Compare the name-only scan with Sigfactory::Receivers.shared?
for direct statements of ordinary instance methods. The experiment
assumes distinct class identities, the literal superclass graph, no
unseen reopenings, and ordinary single inheritance. ActiveRecord::Base
is rooted at Object in the standalone runtime. Its correspondence to
the application is a premise. A nested module can qualify a class name.
A method defined on the module itself has no such unique class owner.

MemoReceivers.keep retains a writer whenever a common instance implies
comparable class owners. The checker replays the gem decision using the
supplied ancestry lists and rejects separation on unrooted chains.
The extractor and the ancestry lists are trusted. Unsupported scopes
keep their writes. Existing dynamic and setter blockers are unchanged.

The name-only scan left 0, 2, 0, 0 candidates without blockers. Under
the stated hierarchy premises this becomes 0, 4, 0, 0. Four dynamic
blockers remain. These are conditional opportunities, with no additions
to Type, Call or Verified Coverage. Run memo_receivers_test.rb and
memo_writes_test.rb under bundle for siblings, nested classes, descendants,
unknown parents, module methods, changed self and reopenings.

## Attribute lists and dynamic writes

Run `ruby verification/inference/memo_attributes.rb ROOT...` with the same
roots. Three previously blocked reads shared a single syntactic cause,
a splat of a constant directly after a symbol-array assignment. One
other read remains blocked by a reflective write with a dynamic name.
After receiver and attribute checks the counts without observed blockers
are 0/0, 4/4, 3/3 and 0/1. These are candidates, not type gains.

MemoAttributes.outcome proves the exact field-name exclusion criterion
for a list of generated writers that can store arbitrary values. The
adapter interns symbol names and fields together, allowing only adjacent
statements in the same class body with a single plain constant splat.
Assume standard attribute macros, stable constant resolution and array
contents between the assignment and expansion, including absence of
intervening hooks. Workspace.variable_sets blockers still take precedence.
Run memo_attributes_test.rb and memo_writes_test.rb under bundle. The
tests include a real Ruby setter, a mismatched constant, a mutation
between statements and an independent reflective write.

This narrows an experimental blocker. Outline already treats implicit
receiver macros separately from reflective writes. No gem switch changed.
Paired output, call statistics and revision-matched proof reports remain
unavailable. Next measure the actual return gains separately from this
syntactic screen before expanding the reflective rule.

## Paired text-only generation on four application trees

The production CLI can measure an isolated **plain project** even when
the Rails bundle cannot boot. This is a controlled experiment on real
Ruby sources. Rails facts, application signatures, dependencies and
runtime contracts are absent. Do not compare its levels to booted
application statistics or publish them as dashboard coverage.

Use the revisions above and the gem code at 67ed36ff, Ruby 3.4.10 and
Scarp (binary SHA-256 prefix 9387d6044f3856). For each root run:

```sh
out=$(mktemp -d)
for mode in 0 1; do
  bundle exec ruby verification/inference/memo_paired.rb "$root" "$out/$mode" "$mode"
done
bundle exec ruby verification/inference/memo_compare.rb "$out/0" "$out/1"
ruby verification/inference/memo_evidence.rb "$out/0" "$out/1"
```

Each tree contains only app/ and lib/ Ruby files under a fresh lib/
directory, with a minimal gemspec. Use the same bundle and environment
for both runs. Init, enable types_from_bodies, generate RBS and run
stats --json. Only SIGFACTORY_IVAR_MEMO varies. Keep the temporary
copies and raw traces private. The comparison requires matching files,
defined keys, distinct call locations and complete checker reads. Counts
are cross-checked against Stats. A separate frozen stats replay produced
identical summaries. The error column counts call classifications, not
independently confirmed defects.

| Target | Files | Typed methods off → on / total | Typed calls off → on / total | Error calls off → on |
| --- | ---: | ---: | ---: | ---: |
| Lobsters | 139 | 91 → 91 / 843 | 1331 → 1331 / 9888 | 3252 → 3252 |
| CodeTriage | 70 | 53 → 60 / 359 | 543 → 558 / 2116 | 521 → 522 |
| Campfire | 190 | 21 → 21 / 888 | 1146 → 1146 / 5252 | 1608 → 1608 |
| Writebook | 117 | 57 → 57 / 544 | 863 → 863 / 3322 | 1119 → 1119 |

No typed method was lost. CodeTriage moved from 14.76% to 16.71% Type
Coverage and 25.66% to 26.37% Call Coverage. All seven gains had memo
expressions in the previous refusal. Fifteen calls moved from untyped
to typed and one to no_method. The latter receiver gained a named type
whose generated surface lacked the requested method. This needs a booted
comparison before drawing conclusions. No default change is proposed.

Four of the seven gains passed the conditional constructor result check
with actual assignment traces and parsed RBS. Three fall outside the
adapter. The three Campfire candidates passed the write screen but did
not gain a type. Verified Coverage remains unavailable for every run.
The proof still assumes faithful traces, stable dependencies including
literal requires, constructor behavior and complete receiver/write facts.

For prioritization, match untyped keys to results.json by owner, side
and method. The callee-result refusal text occurs for 378, 140, 0 and
288 remaining methods respectively. In Campfire, 277 match a possible
method replacement and 291 lack a unique row. These are diagnostics,
not predicted gains. Next inspect the three unsupported gains and
prioritize callee evidence over more speculative write exclusions.

## Optional inputs to memoized constructors

Run memo_optional_test.rb and memo_constructor_test.rb under bundle,
then repeat memo_evidence.rb with the paired outputs above. The adapter
now checks the positional arity of the emitted RBS and accepts one
optional positional input with a literal nil default. MemoOptional.normal
uses the closed history of memo writes and resets. A miss may fail to
return normally. A hit keeps its old identity regardless of the argument.
Omission and explicit nil bind identically, while false remains distinct.
No input-type claim or exception-freedom claim follows. In particular,
an untyped optional argument is still untyped.

The same generated signatures now admit six conditional result checks
among seven CodeTriage gains, up from four. The other trees have zero
additional checks. The last gain executes a block-bearing prefix before
the memo read, even on a hit. Treat its effect as outstanding. The
additional no_method call has a named receiver with no matching method
in the inspected generated class or parent. Plain signatures cannot
distinguish missing runtime surface from a genuine application error.
Keep the switch opt-in and the official verified numerator unchanged.

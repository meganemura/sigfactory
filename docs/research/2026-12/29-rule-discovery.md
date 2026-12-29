# Discovering conditional chain rules

## 1. Can we recover map followed by join?

Base 45f3a80f4. Run from verification/experiments/rulefinder with Ruby 4.1 and Lean 4.36.

```sh
ruby shop.rb
ruby search.rb > /tmp/Generated.lean && diff Rules.lean /tmp/Generated.lean && lean Rules.lean
```

Recovered under conditions. For ordinary explicit calls with lexical context fixed, no arguments and a literal block on map or select only, assume the actual source implements the indicated array contract and actual sink implements its contract on that intermediate array. These include dispatch, refinements and mutations at each call. Consider normal returns only. Ordinary excludes a break replacing the producer result. Shop checks 18 calls plus three adverse probes and one empty control separately from search. Names isolates a changed sink directly.

The human supplied three independent producer contracts (two yielding, one blockless) and two sink contracts with distinct outputs. The full Cartesian product avoids choosing pairs. Positive conjunctions express simultaneous premises. Four result tags include two distractors. Starting at all true, enumerate shortest consistent conjunctions, challenge on all 16 Boolean worlds per pair and greedily restore true bits while failure persists. Unknown calls can give any tag. Among 96 worlds across six pairs, 16 refinements suffice. For map then join, dropping sink fidelity, source fidelity or ordinary exit independently admits integer 42, including via a one-item break to Shop. Nonemptiness drops out.

Against the explicit pair gates in 850df838a consumers.rb and operations in arrays.rb, (a) 1 known, (b) 5 additional pairs, (c) 5 conditionally proved, (d) unmeasured. The additions are map-length, select-join, select-length, rotate-join and rotate-length. These are instances of one composition principle. No claim of novelty across Ruby typing systems. Lean checks each emitted implication over arbitrary values and predicates without axioms. It does not verify the search, Ruby contracts, syntax recognition or applicability. Can an empty receiver bypass the exit premise?

## 2. Which worlds did positive guards miss?

Run the first commands again and then run the following in the same directory.

```sh
ruby cover.rb > /tmp/Signed.lean && diff Signed.lean /tmp/Signed.lean && lean Signed.lean
```

Allow true, false or omitted uniformly on every feature to detect polarity bias. This control fixes each sink result from its contract and examines 81 cubes per pair. Remove any cube that can lose a literal. The ten surviving guards cover exactly 20 safe pair-worlds versus 16 previously. Each yielding pair gains one world with nonempty false and ordinary false. Both rotate pairs stay unchanged. Lean checks all ten guards without axioms. Counting distinct pairs as before gives (a) 1, (b) 5, (c) 5, (d) unmeasured. Four additional guards do not increase the pair count.

Shop's empty select skips break. An initially empty Restocked inserts tea before super and returns the break object, whose join gives 42. This defeats a shortcut from entry emptiness alone. The source contract must guarantee no yield on the empty path. The next experiment should split that guarantee from ordinary array production and search again with adversarial yielding even at size zero.

## 3. Does entry emptiness suffice with an independent yield contract?

Run `ruby split.rb > /tmp/Split.lean && diff Split.lean /tmp/Split.lean && lean Split.lean` in the same directory. Keep the signed grammar and add one independent bit for skipping the block on empty input, motivated by Restocked. Search 243 cubes per pair. Lifting the previous guards unchanged predicts 40 of 192 pair-worlds. Four fail when empty, potentially abrupt and lacking the skip guarantee. The ten minimal guards cover 36. Lean now quantifies over actual block invocation separately. Ordinary paths need no skip guarantee. No proof establishes which implementations satisfy it. The pair counts remain (a) 1, (b) 5, (c) 5, (d) unmeasured. Next, can a break carrying a known array still support the sink, and does a subclass override defeat that inference?

## 4. Can an array-valued break preserve a chain result?

From verification/experiments/rulefinder run the following.

```sh
ruby shop.rb
ruby exits.rb > /tmp/Exits.lean && diff Exits.lean /tmp/Exits.lean && lean Exits.lean
```

Focus on yielding producers. Keep the normal path possible. Give each exit the same two independent facts, array membership and dispatch to a sink satisfying its target contract on that array. A fifth fact rules out break, including by the previous skip proof. Unknown facts permit arbitrary outcomes. Facts must hold for all relevant executions. Assume the two exits exhaust normal chain returns and the escape value reaches the sink.

Search positive conjunctions as minimal sets hitting the missing facts of each unsafe world. Use their union to avoid choosing one sufficient explanation. Of 32 worlds, the no-break control covers four. The second inferred guard requires both facts on both paths and adds one world. Dropping escaped dispatch admits one unsafe world. At the same receipt call site, a plain replacement joins to coffee and a Names replacement joins to 42. The held-out select-length probe likewise returns many for AlteredCount. Five Shop probes passed.

Lean checks both directions against a separate relation over exit, intermediate membership and result membership. Completeness means every rejected assignment admits a countermodel in that relation. It implies neither a realizable Ruby counterexample for each assignment nor a proof of the primitive contracts. Both proofs use standard Lean axioms propext, Classical.choice and Quot.sound. Cumulative pair counts (a) 1, (b) 5, (c) 5, (d) unmeasured. The new guard generalizes existing pairs. Can we infer when normal production itself is unreachable, so a guaranteed escape needs only its own contracts?

## 5. When can an escape stand alone?

Make the two paths symmetric by adding a no-normal fact. Repeat the previous commands, then run `ruby exits.rb --both > /tmp/Both.lean && diff Both.lean /tmp/Both.lean && lean Both.lean`. The search again uses minimal hitting sets, with no special handling for inconsistent assignments.

Four guards cover 25 of 64 worlds under universal safety. One guard excludes both paths. Removing its 16 worlds leaves 9 with a possible return, comprising 4 normal-only, 4 escape-only and 1 with both. Lean proves usable_exact, requiring an abstract witness as well as safety. A witness does not guarantee concrete termination. The three new Shop checks show that an unconditional break in source text can still produce an empty string on empty input or 42 on a nonempty override skipping the block. The no-normal fact needs evidence of invocation and forced escape. The earlier five-world result regenerates unchanged.

Cumulative (a) 1, (b) 5, (c) 5, (d) unmeasured. Next question: can the same search derive a nullable element result for where followed by first, with separate empty and nonempty paths and an adversarial first(limit) overload?

## 6. Does a filtered collection give an optional element or a collection?

Run in verification/experiments/rulefinder.

```sh
ruby query_shop.rb
ruby query.rb > /tmp/Query.lean && diff Query.lean /tmp/Query.lean && lean Query.lean
```

Model where with an explicit predicate as filtering. Model first without an argument as head and first with a natural limit as take. These are explicit semantic assumptions about actual dispatch. No live application or Rails implementation was checked. A Boolean per element records membership in the intended non-nil row type.

Enumerate source lengths 0 through 3, two element classes, all retention masks and limits absent, 0, 1, 2 and 4. The 425 generated examples collapse to 14 distinct fact/result rows. Test all 81 signed conjunctions of source typing, filtered nonemptiness, scalar form and zero limit. To keep overloads separate, allow nonempty subsets of two human-supplied families, nil and row, or empty and nonempty typed arrays. This explicitly makes the optional union available. Keep minimal guards obtaining exactly each target.

Seven guards survive. Scalar results give nil on empty, a row on typed populated input and their union given typing alone. Limited results give an empty array on empty input or zero limit, nonempty typed arrays for typed populated input with positive limit, and typed arrays given source typing and limited form. Nonempty source alone fails when the predicate removes tea. An override returns 42 even at limit zero. Seven independent Shop checks passed.

Lean's filter_bridge connects arbitrary lists, predicates and natural limits to the abstract run relation. All seven implications check. This does not certify SQL, nil or negative arguments, no-argument where, or actual dispatch. Against 850df838a chain/arrays.rb and consumers.rb, first on arrays was known but no where producer occurs in chain/*.rb. Count where-first once across overloads. Cumulative (a) 1, (b) 6, (c) 6, (d) unmeasured. The local target directories lack the four application trees. Next, remove the hand-grouped result families and see whether optionality survives.

## 7. How much did grouping the output grammar decide?

Run `sh verification/experiments/rulefinder/query_check.sh` from the repository root. Keep all 425 examples, the same six tag definitions and four facts. Replace six within-family targets by all 63 nonempty subsets of the generated tags. Compare guard and target together. All seven original combinations recur, including the optional row. Lean checks all 18 resulting implications, including one uninformative full union. No new method pair is counted.

One of the 11 additions requires only an empty filtered result. If argument shape is unknown within the supported domain, nil or an empty array suffices without source typing. Four splatted argument probes exercise both outcomes. A scalar-only prediction fails already for a zero limit. The tag design and head/take semantics remain human inputs. Cumulative (a) 1, (b) 6, (c) 6, (d) unmeasured. Next, withhold zero limits or empty selections during discovery and test whether Lean catches the resulting overgeneralizations.

## 8. Can a biased training set fool the proof check?

From verification/experiments/rulefinder run the following.

```sh
sh query_check.sh
ruby withheld.rb > /tmp/Withheld.lean && lean /tmp/Withheld.lean
```

Keep all signed cubes and use the tightest observed tag union per supported cube, dropping any literal whose removal preserves that union. This is equivalent to the all-subsets search for the full data. The regression check still sees 7 and 18 guards. Split before deduplication. For each hypothesis failing on held-out cases, emit a proof of its negation using a specific Run witness. Prove the others by cases. The next iteration adds the first counterexample in deterministic rule and input order. Held-out cases become training feedback after the initial test.

| Withheld | Raw held out | Initial rules | Initially refuted | Rows added to recover all 18 |
|---|---:|---:|---:|---:|
| Zero limit | 85 | 15 | 4 | 2 |
| Empty filtered result | 75 | 11 | 8 | 5 |
| Either | 145 | 6 | 6 | 7 |
| Source includes foreign element | 350 | 11 | 7 | 8 |

For instance, a typed populated result with a limit need not yield a nonempty array. One retained row and limit zero suffice. Across rounds Lean checks 18 distinct positive proofs and 64 distinct refutations. A refutation exhibits an abstract execution. The Ruby generator supplies a finite list witness separately. No change to dispatch assumptions or counts (a) 1, (b) 6, (c) 6, (d) unmeasured. Can fewer than 12 distinct rows recover all 18 rules?

## 9. Is the smallest replay set also behaviorally complete?

From verification/experiments/rulefinder run the following.

```sh
ruby minimum.rb
ruby minimum.rb --direct
ruby coverage.rb > /tmp/Coverage.lean && lean /tmp/Coverage.lean
```

Fix the same signed cubes and union grammar. Test all 16,384 subsets of the 14 feature/tag rows. A necessary filter requires a witness for every tag of every reference guard. Six rows are forced by singleton choices. Only 240 subsets pass the filter. Relearning on every subset without filtering confirms the exact same matches. One size-12, two size-13 and one size-14 subset reproduce the 18-rule map exactly. The unique minimum drops both empty-filter, zero-limit rows, one per source typing bit. Keeping zero only on empty input instead fails to show that a populated input can also give an empty array.

Lean proves equivalence of the 14-row table and Run in both directions, so even the unique 12-row replay set misses two possible abstract executions. Minimality is a finite Ruby enumeration result. The theorem is about the full table only. Counts remain (a) 1, (b) 6, (c) 6, (d) unmeasured. Next, can a different consumer distinguish the two omitted rows, or will a shared training set transfer to a second query family?

## 10. Does the minimum transfer to the opposite end?

Run `sh verification/experiments/rulefinder/query_check.sh` and `ruby verification/experiments/rulefinder/minimum.rb`. Keep the same 81 cubes and all tag unions to isolate the change of consumer. Use Array first and last as list-model operators, including natural limits. The earlier first certificate regenerates unchanged.

Of 425 inputs, 38 change tag. A matching product followed by a matching foreign object changes row to foreign for the scalar form and rows to mixed at limit one. Nevertheless both full tables have the same 14 distinct rows and 18 rules. Pick one concrete input per minimum first row. Group choices within each row by the last outcome. Of 16 distinct assignments, only four recover all rules. Eight produce five unsound rules each, two produce seven each and two produce ten each. These assignments have unequal multiplicities. The first-enumerated representatives lose the untyped-source row and rows outcomes. Across assignments zero, one or two added rows restore the table of rules.

Lean shows that classifying the last element or the suffix obtained by dropping length minus limit agrees with classifying a reversed list at the front. This transfers all 18 Run implications under the filter and actual suffix contracts, independent of the finite enumeration. This proves tag equality under reversal, not array order equality. Four Shop checks passed. Like where-first, where-last is absent as a pair from the explicit chain baseline although last on arrays is known. Counts (a) 1, (b) 7, (c) 7, (d) unmeasured. Can representative selection avoid the observed losses without looking at last outcomes?

## 11. Can twelve examples both transfer and detect a wrong end?

Repeat the round 10 shell check. Keep the grammar fixed. Score representatives using source, filtered tags and limit before evaluating last. This is a retrospective design after inspecting transfer failures. Compare all possible last-tag assignments among tied choices. Also count differing tags in the first tie break as a test of replacing last by first.

| Selection | Exact assignments / possible | Differences in chosen twelve |
|---|---:|---:|
| Enumeration | 4/16 | 2 |
| Shortest source | 1/4 | 2 |
| Shortest filtered list | 1/1 | 0 |
| Most distinct tags | 4/16 | 3 |
| Different ends then shortest filtered | 1/2 | 3 |
| Also minimize limit | 1/1 | 4 |
| Also ignore ends at zero | 1/1 | 4 |

A mixed two-item input with a limit covering both ends cannot distinguish the ends. Favoring the smaller limit resolves this tie. At zero, favoring distinct ends can leave an unpaired input without changing the result. Ignoring the ends at zero gives a canonical sample closed under reversal of filtered tags at fixed typing and limit. Ruby checks closure and equal observation tallies. Lean transfer_closed proves that closure suffices for equal observation multisets for arbitrary sample lengths. It does not establish that every tie break is closed or that closure is necessary. Counts (a) 1, (b) 7, (c) 7, (d) unmeasured. Next, test transfer to an index consumer where zero names the first position and an out-of-range index yields nil.

## 12. Do twelve representatives transfer to signed indexing?

Run in verification/experiments/rulefinder.

```sh
sh query_check.sh
ruby index.rb > /tmp/Index.lean && diff Index.lean /tmp/Index.lean && lean Index.lean
```

Replace the old argument by every integer from -4 through 4. Use the same signed conjunction learner and arbitrary tag unions. Four facts keep the old search width. One describes source typing. The others compare the index with a multiple of filtered length using coefficients -1, 0 and 1 to treat both directions symmetrically. This grammar supplies both correct boundaries as candidates.

The 85 source/mask pairs give 765 probes, 10 distinct fact/tag rows and 10 rules including the full union. Each of seven canonical 12-case selections, expanded to 108 probes, recovers the full rules. A typed source gives a row when negative length ≤ index < length, otherwise nil. On two elements -2 succeeds but -3 and 2 fail. A two-argument slice gives an array and lies outside the contract.

Lean checks the generated implications for every integer and list of membership bits by adding the length once for negative indices and checking the normalized position. filter_typed transports source typing. Actual single-integer dispatch and ordinary list behavior remain assumptions. As for first and last, array indexing alone was known at 850df838a. Counting where followed by [] once gives (a) 1, (b) 8, (c) 8, (d) unmeasured. Can the boundaries be selected from a larger arithmetic grammar?

## 13. Can the search infer both boundaries without fixed length comparisons?

Run `ruby bounds.rb > /tmp/Bounds.lean && lean /tmp/Bounds.lean` in verification/experiments/rulefinder. Use a half-open interval because array positions are discrete and contiguous. Each endpoint is an independent quadratic in length with each of three coefficients from -2 through 2. This allows shifts, constants and curvature while keeping exhaustive search small. It still assumes one interval. Presence concerns selection of a slot. The generator uses non-nil tokens so a missing slot is observable.

Across lengths 0 through 6 and indices -8 through 8, choose a point splitting the remaining hypotheses as evenly as possible before consulting that point's answer. The separate full-sweep control leaves 9,375 of 15,625 pairs after length zero, 147 through length one and one through length two. For instance the constant interval [-1,1) fits one-element lists alone and accepts index zero on empty input. The adaptive run uses 13 labels and agrees on all 106 unused points. The unique survivor has coefficients (0,-1,0) and (0,1,0). Exhaustive retrospective deletion within this transcript yields three smallest subsets of seven labels. This is no global minimum claim.

Lean proves the generated interval equivalent to slot presence for all list lengths and integer positions. Uniqueness in the grammar is a Ruby enumeration result. The larger grammar confirms the existing pair, so (a) 1, (b) 8, (c) 8, (d) unmeasured. Next, can the learner distinguish a missing slot from an in-range nil payload when the observation is only a Ruby value?

## 14. Does a nil result identify an absent slot?

Run `ruby nullable.rb > /tmp/Nullable.lean && lean /tmp/Nullable.lean` in verification/experiments/rulefinder. Enumerate filtered lists of length 0 to 3 with nil, false and a product token, using indices -4 through 4. Keep the 81 signed conjunctions. Compare observed nil, exclusion of nil from the collection and the two inferred bounds. Use a distinct missing token in the synthetic oracle. Return observations are for counterexamples and guard search only.

Of 360 probes, 224 return nil, comprising 156 misses and 68 hits. Empty and singleton nil at index zero suffice to refute every total classifier using the return value alone. Lean proves this impossibility and the six generated implications, including the uninformative union. Without bounds a non-nil return implies presence, even for false. Nil implies absence if the collection excludes nil. The outer option models slot existence and the inner option models payload nullability. No runtime value justifies an application type. Counts (a) 1, (b) 8, (c) 8, (d) unmeasured. What if fetch supplies an explicit default that may itself be nil?

## 15. Can a default preserve a result type without any index facts?

Run `sh verification/experiments/rulefinder/nullable_check.sh` for rounds 14 and 15. Replace the observed nil and collection facts with two symmetric membership facts, all elements satisfy P and the explicit fallback satisfies P. Retain both signed bounds and enumerate all 81 signed conjunctions. Use the same lists and indices with three defaults. The same 1,080 calls are scored separately for non-nil, product and false membership. Each yields the same 14 abstract rows and seven guards, including one uninformative union.

The search found a positive guard independent of bounds. If the elements and fallback satisfy P then the result satisfies P. Given a valid index the fallback constraint disappears. On either missing side only the fallback determines membership. Replacing fetch by indexing followed by logical or changes 272 of 1,080 values. A singleton false with a product default suffices. Four synthetic Shop controls passed.

Lean proves all seven implications for arbitrary predicates and specializes the inferred index-independent guard to a filtered list. This assumes the actual receiver implements list fetch with one integer and one explicit fallback, no block, and normal argument evaluation. No contract is inferred from Shop observations. No fetch pair appears in the 850df838a chain comparator. Counts (a) 1, (b) 9, (c) 9, (d) unmeasured. Next, what conditional rules survive if missing entries invoke a fallback block capable of returning a different type or breaking?

## 16. Which fallback exits matter to fetch?

Run `sh verification/experiments/rulefinder/nullable_check.sh` and `sh verification/experiments/rulefinder/query_check.sh`. The learner now takes its width from the data. Use 243 signed cubes over element membership, the proved index interval, independent normal and break payload membership, and the choice of exit. These features distinguish an unused fallback from an invoked fallback and keep both payloads symmetric.

For each of 40 lists, nine signed indices, three ordinary values, three break values and two exit choices, compare a literal block to a fallback that always returns the ordinary value. Among 6,480 calls, 2,808 run the block, 936 values differ and 624 change membership in the product predicate. A missing item with normal tea and break 42 defeats the ordinary-only rule. A hit on nil bypasses the block. All misses yielded the original index. Four separate Shop controls passed.

The 40 distinct rows give 11 minimal guards including the full union. A hit only needs element membership. With no index facts, element membership plus both possible exit memberships suffices. A known exit drops the other membership premise. Lean proves each implication for arbitrary predicates and index-dependent exit values using the signed slot model. This assumes ordinary fetch dispatch and either local block completion or a break delivering its payload to fetch. Exceptional paths and other nonlocal transfers are outside the model. Counts (a) 1, (b) 9, (c) 9, (d) unmeasured. Can the search recover the block argument transformation and specialize the exit by its sign?

## 17. Does a sign-sensitive block expose a shifted argument?

Repeat `sh verification/experiments/rulefinder/nullable_check.sh`. Enumerate 625 expressions a·i + b·n + c plus d·n on negative inputs, each coefficient from -2 through 2. The extra term admits the same length correction used for lookup. Generate misses only, since hits do not call the block. Compare indices -7 through 7 for training lengths 0 through 3 and held-out lengths 4 and 5.

Of 625 candidates, 58 match sign, 39 match equality to -1, and one matches the entire yielded integer on 48 training misses. Each set survives 12 held-out misses unchanged. The unique exact candidate has coefficients (1,0,0,0). Adding the length on negatives passes every sign check but changes five equality checks. At length one and index -2, it sends -1 instead of -2, changing a conditional break from returning tea to returning 42. Three Shop controls passed.

Lean checks the synthesized expression reduces to the input and proves the shifted and unshifted arguments give the same sign on all misses. For constant normal and escape payloads, the entire sign-only result agrees on every list, and below the negative bound the escaped value is selected. This does not identify the actual Ruby implementation, prove all 58 candidates equivalent or cover payloads that inspect the argument independently. Counts (a) 1, (b) 9, (c) 9, (d) unmeasured. Next, can the machine identify a sufficient set of Boolean block observations without revealing the exact argument?

## 18. How few Boolean observations identify the fallback argument?

Run `sh verification/experiments/rulefinder/nullable_check.sh`. Keep the 625 piecewise affine expressions from round 17. At each of 48 misses compare the yielded argument for equality or strict less-than with each integer from -2 through 2. These symmetric local tests include sign and boundaries without exposing the whole value. Search survivor masks by increasing subset size after dropping duplicates and supersets. Replacing a mask by a smaller one cannot remove the common winner.

Of 480 probes, 403 different masks reduce to 18 undominated ones. Two predicate forms suffice across inputs (equality to -2 and to 1), and three individual calls suffice and are minimal in this grammar. At length zero test -2, at length one test -2 and 1. In each case compare with the supplied index. This is a retrospective identifying set for one target, not a strategy to identify any unknown candidate in three bits.

With coefficients from -3 through 3, the same transcript admits (0,3,-2,-3) and (2,-3,2,3) alongside identity. Add the length-zero comparison at -1. Lean proves the first three answers force identity within the original bounds and all four force identity over arbitrary integer coefficients. For the lower bound, Ruby constructs and checks a distinct alternative matching even exact values for each of the 17,296 triples of distinct inputs. Repetitions cannot help. Thus four is minimal on this input grid without coefficient bounds. These claims assume the stated expression family and do not certify a Ruby body. Counts (a) 1, (b) 9, (c) 9, (d) unmeasured. Can a block argument rule transfer to a different consumer where missing and present paths both yield values?

## 19. Can the signed slot model transfer to multiple indices?

Run the round 18 check. Switch to values_at to exercise both present and missing positions in one call. Use 81 signed cubes for all source elements satisfying P, all requested indices valid, any index valid and nil satisfying P. Universal and existential summaries are independent features so the empty argument list remains distinguishable. The output predicate is universal membership in P.

Generate 40 lists over nil, false and tea, and 91 ordered index lists of lengths zero through two over -4 to 4. Score each of 3,640 calls against two predicates, equality with tea and inequality with false. The 7,280 observations collapse to 19 rows and six guards. A single out-of-range request defeats a non-nullable result even if every stored element is tea. For example, indices 0 and 1 on singleton tea give tea and nil. When every element and nil satisfy P, no index restriction is needed. With no requests, output membership holds even for a heterogeneous source. Four Shop controls include duplicates and a four-index holdout.

Lean proves all six implications for arbitrary lists of integer indices, under the model that each position contributes its indexed result or nil. The generated filtered corollary reuses the discovered bound-independent guard. Actual dispatch, ranges and coercions remain unchecked. No values_at pair occurs in the 850df838a chain comparator. Counts (a) 1, (b) 10, (c) 10, (d) unmeasured. Next, which additional facts can certify a homogeneous selection from a heterogeneous source without requiring all source elements to satisfy the result predicate?

## 20. Which positions must satisfy the output predicate?

Run `ruby aliases.rb > /tmp/Aliases.lean && lean /tmp/Aliases.lean` in verification/experiments/rulefinder. Change one position k to false in a list of tea. Over lengths 1 to 4 and requested indices -6 to 6, search for one or two affine expressions in k and length n. Coefficients and constant range from -2 to 2 to allow shifts and scaling. No single expression fits 130 probes. Exactly one of 7,750 unordered pairs fits, k minus n and k.

Use two separate facts for avoiding rejected positions through each inferred expression, plus bounds and nil membership. Feed the same signed cube learner as round 19. For [tea, false], selecting 0 and -2 succeeds while selecting -1 exposes false. Ignoring negative aliases would incorrectly accept the latter. Both positive guards require avoiding rejected positions by both names, then either all requests must be in bounds or nil must satisfy the predicate.

On the round 19 panel the earlier positive guards miss 956 of 2,888 safe observations. Freeze the rules and test length five, zero to two requests in -6 through 6 and both predicates. Of 88,938 observations, 31,212 are safe. The earlier guards miss 22,260 of those. The new guards classify both panels exactly. Lean proves their disjunction necessary and sufficient for arbitrary lengths, indices and predicates under list dispatch. The finite comparison uses exact position facts that application analysis may lack. Counts remain (a) 1, (b) 10, (c) 10, (d) unmeasured. What if filter retention is unknown and the position of a bad element can shift?

## 21. Can a rejected position move under filtering?

Run `sh verification/experiments/rulefinder/nullable_check.sh`. Keep a marked row. Each neighbor either must remain or can be independently dropped. Remove impossible rows beforehand. A source [tea, false] with optional tea illustrates the problem. Index zero can now reach false. An optional suffix similarly changes negative indices.

For each side separately, search 125 affine forms in the required and total neighbor counts for each endpoint. Coefficients and intercept range from -2 to 2. This grammar assumes two intervals and tests their interiors by enumerating all independent masks. On 49 configurations with up to three neighbors every endpoint has one fit. Let L and R count possible rows before and after the mark, with l and r required. The inclusive intervals are [l,L] and [-R-1,-r-1]. All 720 configurations with four through six neighbors agree. Across both panels the model recovers 2,046 more reachable indices than the two fixed positions per configuration.

Lean proves the count recurrence fills every integer between the endpoints, and avoiding the inferred intervals is equivalent to avoiding both signed names in every permitted count pair. Apply separately to each potentially rejected survivor. Missing-index nil obligations remain separate. This assumes order preservation and independent choices. Correlated retention may remove intermediate counts. Counts (a) 1, (b) 10, (c) 10, (d) unmeasured. Next, when rows survive as groups, can a modular condition recover the missing ranks?

## 22. Which signed ranks survive fixed-width grouping?

Run `sh verification/experiments/rulefinder/nullable_check.sh`. Give each retained neighbor a group of width w and keep one marked row. Search a stride affine in w and separate positive and negative intercepts with four coefficients in -2 through 2. This permits a constant stride, shifts and scaling. Enumerate the retained group count k between required and possible counts as in round 21. Of 625 expressions only one fits all 54 configurations of widths 1 through 3 and zero through two mandatory and optional groups per side. It gives k times w on the left and minus k times w minus one on the right.

All 288 held-out side configurations at widths 4 through 7 and up to five groups of each kind agree. The interval baseline includes 3,240 unreachable positions summed over those configurations. Two optional neighbors of unequal widths 2 and 3 reach 0, 2, 3 and 5, so using width 2 would wrongly exclude 3 and 5. Lean proves equivalence to the independent retained-count model and the divisibility restriction for fixed width. This is a rank theorem, with actual list shape still a premise. Counts (a) 1, (b) 10, (c) 10, (d) unmeasured. Can the pattern infer one output type of a pair-producing flat_map followed by values_at?

## 23. Can selected positions recover a column type after flat_map?

Run the same shell check, or run `ruby pairs.rb > /tmp/Pairs.lean && lean /tmp/Pairs.lean` in verification/experiments/rulefinder. Assume actual flat_map emits exactly two entries per normal iteration in order and integer-only values_at uses signed slots. Block escape replacing the collection, overrides and variable widths need separate evidence. A one-entry first emission followed by a pair puts a name at index 2. A break can give [42] directly.

Represent each field by its membership bit in an arbitrary predicate. Guided by round 22, expose three independent type facts for first column, second column and nil, and three usage facts for in-range even, in-range odd and missing requests. Enumerate 729 signed conjunctions. This deliberately supplies parity as a feature. The permission to drop unused type premises is learned.

Train on zero to two pairs, zero to three indices in -5 through 5 and both nil policies. The 61,488 observations collapse to 85 rows and eight positive guards. Test on three pairs and three indices in -7 through 7. Of 432,000 observations, 77,760 satisfy the predicate. The guards certify 19,656 with zero false positives. They miss 58,104 because a rejected field elsewhere in a used column can block certification. Five independent Shop controls cover both columns, a miss, variable width and break.

Lean verifies signed parity against actual list flattening, simplifies the generated disjunction to three implications and proves output membership for arbitrary pair lists and index lists. Each used column must satisfy the predicate, and any miss requires nil membership. This is sufficient for concrete lists. The 850df838a chain comparator lacks the pair. Counts (a) 1, (b) 11, (c) 11, (d) unmeasured. Next, can selecting rows within columns close the coverage gap, and which facts add the most coverage?

## 24. Can a request select a row and a column together?

Run `ruby pair_rows.rb > /tmp/Cells.lean && lean /tmp/Cells.lean` in verification/experiments/rulefinder. With the pair shape and parity fixed, label both entries by row identity on lengths zero to two. Search floor division of a shifted signed index by a stride, plus a bias. Both offsets range from -2 to 2 and stride from 1 to 4. Of 100 candidates, 33 probes leave three equivalent forms. Choose the smallest offsets, yielding floor(i/2). Truncation toward zero fails at -1, where the last row should supply its second field.

Replay the entire round 23 test panel of 432,000 observations. Require the same nil permission on misses in every control. Of 77,760 safe observations, column guarantees recover 19,656, row guarantees 33,408 and choosing either guarantee for the whole call 43,344. Choosing per request gives 51,984. Exact field facts recover all 77,760 including all 58,104 earlier misses. The checker compares selected values as well as type membership on every observation. These counts assume the corresponding facts are available. They do not measure the ability to infer those facts at an application site.

Lean proves signed lookup after actual list flattening equals signed row lookup followed by column selection, including misses. It proves the per-request predicate requirement necessary and sufficient. Counts (a) 1, (b) 11, (c) 11, (d) unmeasured. Can the same address calculation infer which column reaches first or last without requiring precise row facts?

## 25. Can an endpoint survive a variable-width flat_map?

Run `sh verification/experiments/rulefinder/nullable_check.sh`. Generalize the two columns to the head and tail of each nonempty emitted group. Give the 81 signed conjunctions both membership facts, whether any group emits and whether nil is allowed. The same learner sees each consumer separately. A nonempty source alone fails when all groups are empty. A break replacing the array by [42] also defeats the emission model.

Per consumer, train on 114 observations with up to two groups of up to two entries and both nil policies. Four positive guards survive for each consumer. For example, if all group heads satisfy P, first satisfies P whenever there is an emission or P accepts nil. If all groups are empty, nil permission suffices. The negative premise that some group tail fails P can itself establish nonemptiness. Lack of evidence for tail membership must not be treated as evidence of failure.

Test three groups of up to three entries. Per consumer 3,375 of 6,750 observations are safe, 1,023 are covered and none are falsely accepted. Five Shop controls include a false payload and leading and trailing empty groups. Lean proves both disjunctions for arbitrary list-valued emitters using actual flatMap. This assumes ordinary completion with list emissions, without certifying Ruby dispatch or implicit conversions. Neither pair appears in the explicit 850df838a chain baseline. Counts (a) 1, (b) 13, (c) 13, (d) unmeasured. Can a prefix or suffix summary recover the remaining 2,352 observations per consumer without examining every group?

## 26. How early can an endpoint be certified?

Run `ruby partial.rb > /tmp/Partial.lean && lean /tmp/Partial.lean` in verification/experiments/rulefinder. Reuse the 81 signed cubes. The four features record whether the inspected side emitted a value, whether its observed endpoint satisfies P if present, whether inspection is complete and whether nil satisfies P. Enumerate 364 training observations over empty groups and accepted or rejected endpoints, including arbitrary short continuations. Three positive guards survive. An emitted nil is a value. Only an empty group permits skipping to the next group.

Replay round 25 per endpoint. With budgets zero through three the partial check alone certifies 0, 3,150, 3,360 and 3,375 safe observations without a false positive. Gains over the earlier 1,023 are 0, 2,254, 2,352 and 2,352 respectively when taking the union. At budget two the earlier rule still covers 15 cases with two empty groups that partial inspection alone misses. Full adaptive inspection visits 7,230 groups per 6,750 observations instead of 20,250. This counts abstract group inspections, not runtime savings. Ruby flat_map must still finish normally. For example a later break can replace the entire accumulated array.

Lean proves the generated disjunction equivalent to safety under every possible continuation when P excludes some value. Without that restriction the check remains sufficient. Both actual append orders and nested option cases are verified. Three Shop controls distinguish a nil payload from absence. Counts (a) 1, (b) 13, (c) 13, (d) unmeasured. Can the method transfer to filter_map, whose false and nil block results both disappear?

## 27. Can an endpoint reveal which block results filter_map retains?

Run the same shell check or generate Lean with `ruby filter_end.rb > /tmp/Filter.lean && lean /tmp/Filter.lean` from the experiment directory. For each endpoint independently enumerate all 16 retention policies on nil, false, zero and tea. The grammar assumes selection preserving order. Singleton observations leave two policies because retaining nil and emitting nothing both produce nil. Adding pairs uniquely rejects nil and false and preserves zero and tea. The distinguishing nil example puts tea after nil for first or before it for last.

Reuse signed cubes on membership of all retained outputs, existence of a retained output, and membership of nil and false. Train on 21 sequences of lengths zero through two with all 16 predicates. Each endpoint gives three positive guards and drops the false permission. For each endpoint, on 16,384 length-five observations, 8,192 are safe and 5,912 are covered without false positives. Substituting compact changes 341 of 1,024 endpoint values. Five Shop probes include a break returning [false], outside the ordinary completion model.

Lean checks the recovered policy against the supplied Ruby truthiness model, then proves both endpoint guards and both exclusions of false for arbitrary lists and block functions. The abstraction groups all other values together. It assumes actual filter_map and endpoint dispatch and no control transfer replacing the result. Ruby probes are not evidence of these premises at a site. Neither pair occurs in the explicit 850df838a chain comparator. Counts (a) 1, (b) 15, (c) 15, (d) unmeasured. Can a short prefix of potentially retained values certify the remaining cases when earlier values have uncertain truthiness?

## 28. What if earlier block outputs may disappear?

Run `ruby uncertain.rb > /tmp/Uncertain.lean && lean /tmp/Uncertain.lean` from verification/experiments/rulefinder. A site supplies a nonempty set of alternatives. Reuse the signed cube grammar on three features: all retained local alternatives satisfy P, a skip is possible, and the suffix satisfies P. Compute the training suffix independently by enumeration. All eight feature rows occur in 3,600 two-site observations. The two positive cubes require local safety together with either no skip or suffix safety. A possibly retained tea followed by zero fails a tea-only predicate when the first site can return false.

On all three-site products of the 15 nonempty subsets of nil, false, zero and tea, times 16 predicates, each endpoint has 13,770 safe cases among 54,000. Stopping at the first potentially retained site gives 8,766 false positives. The earlier all-emissions control certifies 11,978. Inspecting one, two or three sites alone certifies 4,500, 7,380 and 13,770 respectively without false positives. Added to the control, two inspections recover all 1,792 misses. On round 27's singleton panel, additional coverage by budget one through five is 1,400, 1,992, 2,216, 2,280 and 2,280. These are logical budgets. The Ruby harness computes the full comparison panel.

Lean proves exactness for arbitrary independent nonempty alternatives in encounter order, using reversed traces for last, and proves bounded inspection sufficient. The empty suffix yields nil. Ordinary completion remains a premise. Counts (a) 1, (b) 15, (c) 15, (d) unmeasured. What is lost when two sites branch on a shared condition, and which splits suffice to regain precision?

## 29. Which shared branch decisions must be tracked?

Run `ruby correlated.rb > /tmp/Correlated.lean && lean /tmp/Correlated.lean` in the experiment directory. Four sites read A, B, A, B. Each branch emits zero, tea or a skipped value. Enumerate all 6,561 branch tables and eight predicates. Compare no shared flags, A alone, B alone and both. For every rejected independently chosen trace, record which repeated reads disagree. Search all subsets of flags intersecting every such conflict set. Compare the resulting guards against separately enumerated worlds with untracked reads free.

Per endpoint, 17,892 of 52,488 cases are safe under both shared flags. Independent choices certify 16,980. For first, 536 more require A alone among the singletons, 248 require B alone and 96 allow either. Last exchanges the 536 and 248. Each has 32 requiring both. No false positives. For example, A choosing tea or nil then the same A choosing 42 or tea can only return tea at the first retained position. Independent reads can spuriously select nil then 42. Shop checks both directions.

Lean proves, for arbitrary sites, keys and trace evaluators, that tracking a subset suffices exactly when it intersects the conflicts of every rejected trace. A rejected trace with no conflicts is a real failure in this model. This assumes stable Boolean decisions with independent keys. Lexically identical conditions need not be stable under mutation. Counts (a) 1, (b) 15, (c) 15, (d) unmeasured. Next, can one infer which writes require a fresh decision and test the cost of treating every repeated condition as stable?

## 30. When does an intervening write invalidate a shared read?

Run `ruby writes.rb > /tmp/Writes.lean && lean /tmp/Writes.lean` and `ruby query_shop.rb` in verification/experiments/rulefinder. Enumerate the nine total Boolean transition relations, two reads with independent branch outputs from nil, zero and tea, and eight predicates. Expose one reachability and one predicate bit per old/new pair. Search all 6,561 signed conjunctions to allow even negative evidence. This is a complete truth-table representation for two reads only.

Each endpoint has 5,832 observations. First has 2,004 safe cases and last 2,100. Treating reads as stable falsely certifies 144 each, including 24 on reversal alone. The Shop example emits tea or nil, flips the flag, then emits 42 or tea. Starting false gives 42 where stable reads predict tea. Forgetting every relationship avoids errors but misses 168 safe first and 264 safe last cases.

The 126 distinct training rows give 13 positive guards. The second site initially reads only its current flag. Letting it retain the first read as well realizes equality and inequality predicates absent from training. Eight of the remaining 18 total-relation rows are falsely accepted. Adding one failing row at a time yields nine guards exact on all 144 total rows. Allowing an old state to be impossible leaves 17 safe cases uncovered. Retraining on all 256 rows produces 16 guards. Lean proves their disjunction equivalent to requiring the predicate on every reachable transition for arbitrary Boolean relations. An empty relation is vacuously safe and does not establish a returned value. The caller must justify the transition relation and per-path result contracts.

Counts (a) 1, (b) 15, (c) 15, (d) unmeasured. Can the retained-count analysis transfer to filter_map followed by fetch when a skip changes which output occupies a signed position?

## 31. Can a signed fetch select the right retained value?

Run `sh verification/experiments/rulefinder/nullable_check.sh` and the separate round 30 command. For a nonnegative target, split the grammar by zero versus positive and each of four block output tokens. Offer five actions per cell: return current, consult the tail at the same, previous or next index, or return the default. On all 85 lists of length zero through three and targets 0 through 3, each cell has a unique survivor. Nil and false preserve the target. Zero and tea either supply the result at zero or decrement the target. For negative indices -4 through -1, search affine offsets on reversed input with both coefficients in -2 through 2. Only minus i minus one survives.

Hold out all 1,024 lists of length five and indices -6 through 6. The learned scan agrees on all 13,312 calls including 8,192 defaults. Indexing the unfiltered list changes 7,712 results. Four independent Shop controls include zero, false and a break replacing the collection. On [nil, tea, false, 0], index -2 gives tea after filtering rather than false.

Lean proves scan equality with signed lookup after filterMap for arbitrary block output sequences and integers. The two truthy training tokens are abstracted into one payload class. Predicate membership follows from the selected slot or fallback. The only way to return false is a miss with false default, and that combination always returns false. This assumes normal list production and actual explicit-default fetch semantics. It does not infer which block outputs occur at a site. The 850df838a comparator lacks the pair. Counts (a) 1, (b) 16, (c) 16, (d) unmeasured. Next, can the same scan operate on uncertain block outputs and prove exactly when the default type is unnecessary?

## 32. When can the fallback type be dropped under uncertainty?

Run `ruby fallback_bounds.rb > /tmp/Bounds32.lean && lean /tmp/Bounds32.lean` in verification/experiments/rulefinder. Allow every nonempty subset of nil, false, zero and tea at each site. For both necessary and possible hits, fit the radius of the previously recovered signed interval using 625 affine expressions over counts of mandatory, possible and total sites plus an intercept, coefficients from -2 through 2. This supplies summary features but leaves their roles open. All 241 panels of up to two sites yield unique fits.

Write m for the number of sites guaranteed to emit and M for those that can emit. Index i guarantees a hit exactly when -m ≤ i < m. A hit is possible exactly when -M ≤ i < M. On three sites with indices -4 through 4, enumeration gives 4,050 guaranteed hits, 14,175 guaranteed misses and 12,150 mixed cases. Using the original length as a guarantee would falsely discard the fallback in 16,200 cases. For [optional tea, false, zero], -1 always hits zero while -2 may miss. The Shop check exercises both choices.

Lean proves both length extrema attainable and all traces bounded, then checks both inferred equivalences for arbitrary integer indices and independent nonempty alternatives. These concern the fallback path. A hit may itself have the same type as the fallback. Counts (a) 1, (b) 16, (c) 16, (d) unmeasured. Can a shared condition guarantee a hit even when no individual site must emit?

## 33. Can sharing make the fallback unreachable?

Run `ruby shared_bounds.rb > /tmp/Bounds33.lean && lean /tmp/Bounds33.lean`. For each stable Boolean flag, count emissions in each of its two settings. Each site reads one flag, and distinct flags vary independently. Search a local binary operator and a fold from zero for each extremum. Both positions use the same six candidates: projections, min, max, sum and absolute difference. The 400 two-flag training panels leave one of 36 compositions per extremum, summing the per-flag minima or maxima.

Test three flags each read twice, all 4,096 emission tables and indices -7 through 7. Of 61,440 queries, 15,360 always hit and 27,648 always miss. Relative to independent sites the learned rules certify 3,072 additional guaranteed hits and 3,072 additional guaranteed misses. Two complementary emissions controlled by one stable flag guarantee exactly one output even though neither site must emit by itself. The Shop control checks both flag values, including zero as a retained payload.

Lean proves the extrema attainable and the signed hit summaries exact given per-flag counts and independent stable flags. No inference about how many times a source expression executes or whether a flag is stable is made. Counts (a) 1, (b) 16, (c) 16, (d) unmeasured. Next, can we infer the selected type when the two possible emitters differ in type and the count is already fixed?

## 34. Does a fixed count determine the selected type?

Run `ruby interleaved.rb > /tmp/Interleaved.lean && lean /tmp/Interleaved.lean` in verification/experiments/rulefinder. Each independent stable flag controls two complementary sites in arbitrary source order. Exactly one emits. Mark a site and fix its flag to emit. Count other pairs entirely before it (B), straddling it (S) or entirely after it (A). Search each signed interval endpoint among 625 affine forms in these counts with coefficients and intercept in -2 through 2. The grammar assumes intervals and tests all interior positions.

Across 104 marked sites from all layouts with one to three pairs, each endpoint has a unique fit. The ranges are [B,B+S] and [-S-A-1,-A-1]. Test all 105 four-pair layouts, eight valid signed indices and 256 assignments of type membership. The predicted sites agree with enumerating all flag choices. Of 215,040 observations, 17,088 are universally safe. Requiring all sites to be safe certifies 840. Taking the first world alone falsely certifies 90,432. For [A tea, B zero, not A tea, not B zero], index -2 can select tea or zero despite constant length two.

Lean proves the inferred intervals and predicate test exact in a rank model where each straddling flag independently contributes zero or one earlier output. Mapping source code to this layout remains an assumption. Misses remain subject to the separate default condition. Counts (a) 1, (b) 16, (c) 16, (d) unmeasured. Can two requested positions recover a joint property lost when their possible sources are combined independently?

## 35. Which source pairs can values_at select together?

Run `ruby joint.rb > /tmp/Joint.lean && lean /tmp/Joint.lean` from the experiment directory. For filter_map followed by two distinct, increasing, in-bounds values_at requests, retain the complementary flag model. Fix two ordered source sites from different flags. Ignore their unchosen partners. Partition other sites into before, between and after. Each remaining flag selects one of its two regions. For each region compare the requested count with the number of flags forced there and the number able to land there. Search all 64 positive conjunctions of these six facts. This supplies the partition and comparisons, withholding the required combination. Counts must total the number of remaining flags.

Among 705 training examples with zero through three other flags, only the full conjunction fits. Testing all 945 five-flag layouts and ten index pairs gives 211,830 candidate source pairs by independent projections, 149,283 after ordering and removing same-flag pairs, and 109,620 under the learned condition. All 109,620 agree with direct enumeration of the 32 worlds per layout. These layouts reuse region patterns from training. The units are candidate pairs across requests, not application locations.

The reduced Shop witness pairs sites (0,2), (1,4), (3,5). At indices zero and one, 1 and 3 are individually possible. Together they would force site 2 between them or site 0 before them. The learned condition removes [1,3]. A tuple union can preserve this distinction while separate field unions lose it.

Lean proves exactness for all nonnegative region counts under the total constraint by constructing the number of flags assigned each way. It transfers this to arbitrary predicates on tuple values. The mapping of actual source sites to independent complementary flags, stable per-site value facts and ordinary method behavior remain premises. Repeated indices and out-of-range requests are excluded. The explicit 850df838a comparator lacks filter_map followed by values_at. Counts (a) 1, (b) 17, (c) 17, (d) unmeasured. Does the same conjunction suffice for three requested positions, or does it miss a joint capacity constraint?

## 36. Are individual region bounds enough for three requested sites?

Run `ruby triple.rb && lean Cuts.lean` in verification/experiments/rulefinder. Keep the independent complementary flags. Three ordered sites partition other emissions into four regions. For every nonempty proper subset of regions, compare the requested count there with the number of flags forced into it. This grammar extends the preceding lower bounds, and complements express upper bounds because total counts agree. Search all 16,384 conjunctions of the 14 tests.

With up to two other flags, 16 conjunctions fit 591 cases. Through three flags, only the full conjunction fits 4,991 cases. On four held-out flags, 3,809 of 25,025 cases are realizable. Single-region bounds admit 474 additional impossible cases. The full rule agrees exactly. In the smallest failure one flag chooses region 0 or 1 and another chooses 2 or 3. Demand (0,0,1,1) passes individual bounds but the first flag must land in the first two regions. Restoring the marked sites in 32 concrete worlds rules out output [1,3,5] for requests [0,1,3] while allowing it for [1,2,4].

Lean proves exact_cuts for arbitrary region types and any finite list of independent two-way choices, including choices with both ends in one region. With equal totals the subset tests are equivalent to existence of a choice matching all requested counts. The construction removes one flag at a time. If neither endpoint were possible, two tight subsets would contradict the bound on their union and intersection. The theorem begins at the region model. It does not prove that an application implements complementary flags. Counts (a) 1, (b) 17, (c) 17, (d) unmeasured. Can a rule normalize negative, repeated and missing requests before testing the jointly selected sites?

## 37. Can one joint query serve repeated, reordered or missing positions?

Run `ruby requests.rb > /tmp/Requests.lean && lean /tmp/Requests.lean` from the experiment directory. On lists of distinct source identities of lengths zero through three, fit an index address separately on either side of zero. Use all 125 affine functions of index and length with small coefficients and intercept, rejecting addresses outside the list. Among indices -5 to 5 the unique formulas are i for nonnegative inputs and i plus length for negative inputs. Modulo would wrongly turn -3 on a two-item list into an in-range request.

Sort and deduplicate valid addresses, test the joint source tuples by the round 36 subsets, then replay the original requests, inserting nil for misses. Compare all triples over -5 through 5 on 105 four-pair layouts. The 139,755 queries include 48,720 with valid aliases and 85,995 with misses. The cached calculation uses 1,575 distinct layout and address-list pairs and reproduces all 1,070,643 output tuples across requests without extras. Modulo changes all 85,995 queries with misses. Three Shop checks include an empty array.

Lean proves replay exact for any list of signed integer requests and any family of outputs of a common length, provided all entries of a candidate table are supported together by one output. This last qualification excludes assembling independent marginal choices. A missing slot is represented externally as none and can be collapsed to Ruby nil. No Range argument is covered. Counts (a) 1, (b) 17, (c) 17, (d) unmeasured. If length varies by branch, which length distinctions must be preserved when reusing an address list?

## 38. Can a variable-length output reuse an address calculation?

In verification/experiments/rulefinder run `ruby requests.rb > /tmp/Reuse.lean && ruby reuse.rb >> /tmp/Reuse.lean && lean /tmp/Reuse.lean`. Use index-labelled lists of lengths zero to three and indices -4 through 4. On 144 observations search 81 signed cubes over length equality, index sign and validity on each side. Three guards suffice: equal lengths, nonnegative hits on both sides, or misses on both sides.

Hold out distinct lengths four through eight and ordered triples over -9 through 9. Exactly 10,900 of 68,590 comparisons preserve addresses. Checking only the hit pattern falsely accepts 24,602 and comparing only sorted unique addresses falsely accepts 1,368. At lengths one and two, [0,1,-1] changes its missing pattern. For the stronger sorted-set counterexample take [0,1,-2] at lengths two and three. Both sets are {0,1} but the last address changes from zero to one.

Lean proves the guards equivalent to per-index address equality, proves ordered replay against the current output, and shows comparing extreme lengths suffices for every intermediate length. This reuses addresses only. The selected values and their types can still change. The four application gitlinks are uninitialized and their local directories empty. Counts (a) 1, (b) 17, (c) 17, (d) unmeasured. Next, which consumer types remain predictable without any address facts, using only whether a retained result exists?

## 39. Which exact Boolean types survive without positions?

Run `ruby predicates.rb > /tmp/Pred.lean && lean /tmp/Pred.lean` from verification/experiments/rulefinder. Search five no-argument, no-block consumers after filter_map. For each output polarity enumerate 301 conjunctions of up to two signed threshold tests. Counts are total inputs, nil, false and retained values. Thresholds 1 to 3 admit empty and singleton tests as well as larger cutoffs. The empty conjunction permits a constant result.

On 341 sequences of length zero through four over nil, false, zero and tea, the shortest survivors ignore the three control counts. Empty and none are true exactly at zero retained values, any at a positive count and one at exactly one. All is always true, including for empty output. Presence alone cannot distinguish [0] from [0,0] for one. Each formula survives 3,125 length-five cases over nil, false, zero, empty string and empty array. The latter two are truthy. Six Shop probes include an all block returning false and break [false], both outside the contract.

Lean checks all five equivalences for arbitrary block output lists, assuming normal Ruby truthiness filtering and ordinary consumer dispatch. These refine a Boolean to a singleton truth value. The explicit chain comparator at 850df838a lacks these five pairs. Counts (a) 1, (b) 22, (c) 22, (d) unmeasured. Can correlated outputs force one? to be false even when the minimum and maximum retained counts straddle one?

## 40. Can one? be ruled out when the count interval contains one?

Run `ruby singleton.rb > /tmp/Singleton.lean && lean /tmp/Singleton.lean` or the combined shell check. For each stable independent flag supply the count under its two settings. Learn composition for zero and one separately using 729 signed cubes over whether each side can emit zero, one or two. This offers an irrelevant count as a control. Composition is learned on two operands and then folded over any number of flags.

Training only on two-setting groups with counts 0 through 2 produces four positive guards for zero and ten for one. These make 17 and 25 mistakes respectively on 225 pairs of nonempty count sets drawn from 0 through 3. For example, a side that cannot emit one or two might emit only three, not zero. Training on the larger panel leaves one guard for zero and two for one. Both sides must permit zero for zero. One requires either side to permit one and the other zero. The count-two facts disappear.

On 9,261 three-flag panels with counts through five, enumeration agrees with the fold throughout. Exactly 631 permit one. Min and max alone leave 124 more unresolved even though one is impossible. In Shop, two entries controlled by the same flag yield zero or two and never one. Complementary flags yield exactly one. Lean proves the learned fold exact for arbitrary lists of independent two-way count choices. Applying round 39 requires justified per-flag emission counts and ordinary dispatch. No new pair is counted. Counts (a) 1, (b) 22, (c) 22, (d) unmeasured. Next, can these rules distinguish empty outputs from all-false payloads when map replaces filter_map, and what transfers to predicate consumers with a block?

## 41. Which exact truth values transfer to map?

Run `ruby map_predicates.rb >/tmp/M.lean && lean /tmp/M.lean`. Extend round 39 with a combined discarded count to make the cost of testing either truth class symmetric. Among 466 conjunctions per polarity on the same 341 examples, shortest survivors use total size zero for empty, positive truthy count for any, zero truthy for none, zero discarded for all and exactly one truthy for one. All pass 3,125 held cases each. Relative to filter_map there are 32 differences for empty and 2,882 for all, zero for the others. Even [false] separates both changed results.

Lean proves each singleton Boolean criterion for arbitrary total maps under ordinary no-block consumer semantics. Shop controls include nil, false and zero. Five additional pairs absent from the same explicit comparator bring (a) to 1, (b) and (c) to 27, (d) unmeasured. Which consumer blocks preserve results across producers?

## 42. When can a predicate block be transferred?

Run `ruby predicate_transfer.rb >/tmp/T.lean && lean /tmp/T.lean`. For each of any, none, all and one, classify all 16 truth tables on nil, false, zero and tea by agreement between map and filter_map across 85 lists of lengths zero through three. Enumerate 81 conjunctions with each entry true, false or unconstrained. This includes constraints on retained values as controls. Each consumer admits four tables and a unique exact conjunction. It also classifies all 32 tables over nil, false, zero, empty string and empty array by agreement across 3,125 length-five lists.

All requires truth on both nil and false. The other three require falsity on both. Lean proves necessity by singleton inputs and sufficiency by induction for arbitrary payloads and total pure predicates, comparing Boolean results only. For one the induction tracks the full matching subsequence. In Shop [nil] distinguishes one with nil? and [false, tea] gives equal any results but different call traces. The condition is universal over lists, so individual lists can agree without it. No new pairs. Counts (a) 1, (b) 27, (c) 27, (d) unmeasured. When does short-circuiting prevent a break value from reaching the result type?

## 43. Does the first potential break contribute its payload?

Run `ruby predicate_break.rb >/tmp/B.lean && lean /tmp/B.lean`. Supply an event stream of normal block returns followed by a break. Search both truth classes and thresholds one through three for a count below which the payload escapes. Three tests whether two matches can still be followed by a call. A unique guard survives per method on 127 Boolean prefixes through length six. Any and none require zero truthy returns, all zero falsey, one fewer than two truthy. The payload reaches the caller in 7, 7, 7 and 28 prefixes respectively.

On 16,384 length-seven prefixes over nil, false, zero and empty string per method, 128, 128, 128 and 1,024 reach break with no prediction errors or calls past break. Shop includes a nil payload and a second truthy result suppressing a symbol payload. Lean verifies the inferred thresholds by induction against supplied short-circuit transitions with a prior-match bit for one (initially false). Tagged results distinguish control flow even for Boolean payloads. This assumes the prefix and first potential break are justified, excluding earlier exceptions and nontermination. No new pairs. Counts (a) 1, (b) 27, (c) 27, (d) unmeasured. Can order uncertainty alone force a union of Boolean and payload results?

## 44. Can uncertain break positions force two result branches?

Run `ruby break_window.rb >/tmp/W.lean && lean /tmp/W.lean`, which includes round 43. Insert one potential break anywhere in a closed interval of gaps in a fixed sequence of normal predicate events. For each of two existential labels (payload possible, ordinary Boolean possible), search eight signed features from four candidate evaluations. The earliest, latest and middle gap sample the interval, while the global last gap controls for ignoring bounds.

Training on all 351 intervals across Boolean words through length four leaves a unique test for each label in all four methods. Payload is possible iff the earliest gap reaches break. Ordinary return is possible iff the latest gap misses break. Shop one on [0, tea] yields payload, payload, false across its three gaps, so a middle sample misses a result branch. All 114,688 intervals per method on length-six words over nil, false, zero and empty string agree. Both branches occur in 33,408 intervals for each of any, none and all, and 38,784 for one.

Lean proves eight equivalences by splitting the varying segment into a prefix and suffix and using count monotonicity. The endpoints must be feasible and the normal events stable under insertion. Tagged control branches need not be disjoint Ruby types if the payload is Boolean. Counts (a) 1, (b) 27, (c) 27, (d) unmeasured. Next, if two different payloads compete in overlapping intervals, can independent reachability tests overstate the return union?

## 45. Which competing breaks can reach the caller?

Run `ruby break_race.rb >/tmp/R.lean && lean /tmp/R.lean`. Independently insert A and B in closed gap intervals, A first on ties. For each tagged outcome learn which single corner witnesses existence. Corners test extremal orderings without supplying a preferred direction. On 3,852 training panels across the four consumers and Boolean words through length three, each label has a unique survivor. A uses earliest A and latest B, B the reverse, normal both latest.

On 57,600 panels per consumer over length-four words of nil, false, zero and empty string, all three tests agree with exhaustive insertion. Treating the breaks separately adds 1,632 impossible A and 4,848 impossible B labels per consumer for any, none and all. For one these counts rise to 5,088 and 11,568. At gap zero both alone are possible but only A wins a tie. Shop probes also swap the order and place a truthy return first.

Lean proves all three existential equivalences for independent intervals given a fixed cutoff (first gap where normal short-circuiting has already happened, or beyond the last gap). This abstracts round 43's monotone counts. The proof assumes the cutoff and tie convention. Counts (a) 1, (b) 27, (c) 27, (d) unmeasured. What summary suffices when positions are coupled and corners are infeasible?

## 46. What if the two break positions share a choice?

Run `ruby coupled_race.rb >/tmp/C.lean && lean /tmp/C.lean`. Search 40 representative selectors per result. Five order filters (unrestricted or either direction with or without equality) expose tie sensitivity. Minimize or maximize either coordinate, their minimum or their maximum to test joint versus marginal information. Require every tied optimum to work and an empty selection to predict absence.

Training on 144 two-world panels for any over length-two Boolean words leaves two equivalent selectors each for A and B and one for normal. Among pairs with A first including ties, minimize A. Among pairs with B strictly first, minimize B. In either group minimizing the smaller coordinate is identical. For normal maximize the smaller coordinate across all feasible pairs. Retain at most three feasible witnesses.

All survivors transfer to 4,480 three-world panels per method over length-three words of zero and nil. Using independent interval bounds instead adds 94 A, 588 B and 431 normal labels for each of any, none and all. For one these counts are 162, 648 and 422. In Shop, gaps (0,1) or (1,0) around a truthy event allow either payload. Combining the marginal maxima invents (1,1) and a normal true return.

Lean proves preservation for any feasible subset covering each eligible pair by an equally good or better eligible representative under the selected score. Finite extrema supply this premise when present. The proof assumes a common cutoff across worlds and does not certify a Ruby selector implementation. Counts (a) 1, (b) 27, (c) 27, (d) unmeasured. When the cutoff also changes with the shared choice, can a relative score replace absolute gap positions?

## 47. Can the cutoff vary with both break positions?

Run `ruby varying_race.rb >/tmp/V.lean && lean /tmp/V.lean`. Probe the first unreachable gap k using a sentinel, with length plus one for exhaustion. Collapse identical triples of positions i, j and cutoff k with their Ruby label. Reuse round 46's order partitions and smaller gap. Search 30 selectors per label by adding a signed multiple of k from −2 through 2 before taking an extremum. Zero recovers absolute position and the other weights test direction and scaling.

Among 2,016 two-world panels for any on length-three Boolean words, only weight −1 survives for each result. Minimize min(i,j) − k separately for i ≤ j and i > j to witness A and B respectively. Maximize it globally for normal. All tied choices work on every three-world panel over zero and nil, 41,664 each for any, none and all and 17,296 for one. These panels change arity but can reuse training triples. Absolute position fails to guarantee normal detection in 6,885 panels each for the first three methods and 931 for one. In Shop any, A at gap one after tea is blocked, while A at gap two after nil and false wins.

Lean proves three preservation equivalences assuming feasible representatives cover the learned scores. Cross addition avoids truncated natural subtraction. Counts (a) 1, (b) 27, (c) 27, (d) unmeasured. Can the representative selection itself be verified for finite lists, including empty groups?

## 48. Does a concrete selector discharge the coverage premise?

Run the round 47 command again. Keep the same learned grammar and generate three applications of a verified minimum selector, negating the score for maximum. Pick the first tied optimum and return none on an empty group. The induction establishes membership and optimality or emptiness. A second lemma uses the winning order and score monotonicity to prove that the selected outcome matches the target iff some input world has that outcome. No supplied representative or coverage premise remains.

As a separate control, replay first-tie selection on all 4,681 ordered lists of zero through four worlds from eight length-one any observations, allowing repetition. The empty list yields no outcomes. A list consisting only of ties in position excludes B even if its score would be favorable. Each of the three existence tests agrees throughout. Lean covers arbitrary finite lists of natural position and cutoff triples under the round 45 model. It does not certify the extraction of those triples from Ruby. Counts (a) 1, (b) 27, (c) 27, (d) unmeasured. Can we derive the cutoff from normal events and prove the link to the short-circuit evaluator?

## 49. Can normal events predict both the cutoff and the ordinary result?

Run `ruby event_cut.rb >/tmp/E.lean && lean /tmp/E.lean`. For a guaranteed potential break at a valid gap, search 72 predictors per method. Choose a truth class, occurrence one through three, an offset zero through two from its zero-based index, an exhaustion adjustment zero or one and either ordinary Boolean. This includes off-by-one alternatives and permits distinct results for methods with identical cutoffs.

Across 129 gap placements on Boolean words through length four each method leaves one formula. Use the gap immediately after the first truthy for any and none, first falsey for all and second truthy for one. Missing occurrences yield length plus one. At or beyond the cutoff only any returns true. Shop distinguishes exhaustion from a last-element stop despite identical normal call counts. On 28,672 placements per method over length-six words of nil, false, zero and empty string, 8,128 reach the payload for each of any, none and all and 15,808 for one, with no errors.

Lean proves full tagged result equality to round 43's evaluator for valid gaps by induction, generalizing the one state to allow a prior match. This presumes a potential break, so normal exhaustion without a break is outside the result formula. Counts (a) 1, (b) 27, (c) 27, (d) unmeasured. Can this replace measured cutoffs in the finite representative proof?

## 50. Can a finite set of event traces replace cutoff observations?

Run `ruby event_selection.rb >/tmp/ES.lean && lean /tmp/ES.lean`. Compose the unchanged occurrence grammar from round 49 with the learned selectors from rounds 47 and 48. The only added structure is a trace of normal predicate results with two valid gaps, using A before B at equal gaps. The first break bounds the prefix passed to the short-circuit evaluator. This tests composition without an additional fitted guard.

For each method enumerate 6,400 placements over all length-four words of nil, false, zero and empty string. Compare actual Ruby Boolean or symbol to prediction with no sentinel query. Ties and both ends are included. All agree. As a boundary control, swapping priority at gap zero changes the returned symbol even on an empty word. Missing potential breaks remain outside the model.

Lean proves that encoding computes the same outcome tag as prefix evaluation. Twelve equivalences then connect existence in arbitrary finite trace lists to the three executable selectors for each method. Normal is a tag here, with its exact Boolean supplied by round 49. Extraction of stable traces from arbitrary Ruby code is still assumed. Counts (a) 1, (b) 27, (c) 27, (d) unmeasured. Next, do the no-block predicate refinements transfer to select, whose retention choices can preserve falsey payloads?

## 51. Which input counts determine predicates after select?

Run `ruby selection_masks.rb >/tmp/S.lean && lean /tmp/S.lean`. Supply normal selection semantics and a trace pairing each payload with a block decision. Partition by both truth values. Search all 16 subsets of the four cells and test their summed counts for zero, positive, exactly one or more than one. This admits independent counts, intersections and irrelevant cells at equal cost.

On 85 traces through length three over nil and zero with Boolean decisions, each consumer leaves one of 64 rules. Empty tests zero accepted, any and none test positive and zero accepted truthy, all tests zero accepted falsey, one tests exactly one accepted truthy. All pass 32,768 length-five traces over false, empty string, empty array and nil with nil or zero block returns. Grouping by total accepted and total truthy alone leaves 10 ambiguous groups each for any, none and all and 13 for one. Selecting nil versus tea from [nil, tea] separates all four with equal marginal counts.

Lean proves the five input-side tests on arbitrary traces for standard Array dispatch, normal completion and no consumer block. Shop also probes break [0] outside that contract. Five new pairs relative to the explicit 850df838a comparator. Counts (a) 1, (b) 32, (c) 32, (d) unmeasured. Can we infer the producer decision table as well and transfer to reject without supplying its polarity?

## 52. Can lengths teach retention polarity before predicate inference?

Run the round 51 command again. Search all 16 per-element decision tables on the two truth bits, allowing dependence on payload, block, both or neither. Training observes only the output length. On eight length-two traces with one true and one false decision both producers admit the same two tables, masks 5 and 10. For example, with decisions false then true on [nil, tea], each output has length one. Adding the eight same-decision traces leaves only 10 for select and 5 for reject. Each predicts the full ordered output on 32,768 length-five traces with nil and empty-array decisions and four payload choices. Order preservation is supplied, not inferred from lengths.

The independent 64-rule search from round 51 finds five unique reject rules on 85 traces. They count all false decisions for empty, truthy payloads with false decisions for any, none and one, and falsey payloads with false decisions for all. All five pass 32,768 held traces each. In Shop, rejecting on zero discards everything and rejecting on nil retains even false. Lean checks the learned tables against the supplied dispatch models and rewrites with those equalities in each predicate proof. The ordinary dispatch and normal completion assumptions remain. Five additional pairs absent from the same comparator bring (a) to 1, (b) and (c) to 37, (d) unmeasured. Can the learner detect when truth bits are insufficient, particularly for compact where false and nil diverge?

## 53. Which consumers need more than truth bits after compact?

Run `ruby compact_masks.rb >/tmp/C.lean && lean /tmp/C.lean`. Group inputs by the entire truth sequence before testing count hypotheses. On 40 words through length three over nil, false and zero, [nil] and [false] collide for empty and all. Lean proves that no function on the truth sequence can solve either task. Both singletons are minimal since there is only one empty word.

Use all eight masks of the existing Value constructors with four count tests from round 51. This permits any separation of nil, false and other, with no preference for non-nil. Each method leaves one rule. Empty tests zero non-nil, all tests zero false, and any, none and one test positive, zero and singleton truthy counts respectively. Lean proves these against ordinary nil removal and block-free predicate semantics. Shop includes mixed [nil, false, tea].

Each rule agrees on 15,625 length-six inputs including empty strings and arrays. Compared with identity filter_map, empty differs 63 times and all 11,529 times, the other three never. Five pairs absent from the explicit 850df838a consumer set. Counts (a) 1, (b) 42, (c) 42, (d) unmeasured. Does distinguishing the three constructors suffice after uniq, or do we need equality between occurrences?

## 54. Does uniq require knowing equality between occurrences?

Run `ruby uniq_masks.rb >/tmp/U.lean && lean /tmp/U.lean`. Double round 53's grammar to 64 rules by counting either occurrences or distinct values for every mask. The extra choice tests whether multiplicity matters without privileging a particular consumer. On 85 words through length three over nil, false, zero and one, empty, any, none and all each leave both count modes with the same presence test. Prefer the raw version. Only one requires exactly one distinct truthy value. The first collision after erasing payloads is [0,0] versus [0,1]. Lean rules out even an arbitrary function of the constructor sequence for that task.

Each survivor agrees on 7,776 length-five words over nil, false, integer zero, float zero, empty string and empty array. Removing uniq changes one in 524 cases and no other predicate. Shop separates 0 and 0.0 despite Ruby numeric equality. A constant key block collapses these two and is excluded.

Lean assumes payloads represent stable Ruby hash/eql? classes respecting truthiness. The first four proofs need only equal membership of input and output. The fifth adds duplicate freedom and characterizes the unique truthy class directly on the input. No order premise or verification of Ruby hashing is claimed. The 850df838a comparator knows uniq but lacks these five consumer pairs. Counts (a) 1, (b) 47, (c) 47, (d) unmeasured. With a key block, can one infer which truth values survive when the first representative of a class matters?

## 55. Which representative predicts predicates after keyed uniq?

Run `ruby keyed_uniq.rb >/tmp/K.lean && lean /tmp/K.lean`. For each key group try first, last, existential and universal truth. Count all groups or groups with either resulting bit and reuse four count comparisons. These 48 candidates test directional selection against order-independent summaries. On 85 traces through length three with two keys and nil or zero payloads, empty admits all four representatives with zero total groups. The other four uniquely select first. Any, none and one require positive, zero and singleton counts of truthy firsts respectively. All requires zero falsey firsts.

On 46,656 length-six traces with nil, integer zero and float zero keys and false or empty string payloads, all survivors agree. Substituting last fails 10,572 times each for any, none and all and 20,988 times for one. In Shop a shared key on [false, tea] versus [tea, false] reverses all four sensitive results.

Lean proves input-side tallies against a supplied left-to-right scan retaining the first occurrence of each key. The tally tracks all previous keys including repeats, the scan stores keys once. Assume stable key classes, normal block completion and ordinary dispatch. No new pair for a block variant. Counts (a) 1, (b) 47, (c) 47, (d) unmeasured. Can independently summarized chunks be merged without losing first representatives?

## 56. Can separately scanned chunks be combined exactly?

Run `ruby keyed_merge.rb >/tmp/M.lean && lean /tmp/M.lean`. Search 32 merges. On each side independently retain any subset of shared and unshared keys, then concatenate the selected subsequences in either order. This allows dropping both shared occurrences, keeping both or choosing a side. On 441 pairs of chunks of length zero through two over two keys and two truth bits, counts leave two orders. Exact key and truth sequences uniquely require all of the left followed by right entries with keys absent on the left.

All 46,656 length-six traces over three keys and two truth bits agree under both parenthesizations of three length-two chunks. Naive concatenation of chunk summaries fails one in 17,712 cases. Two singleton Shop chunks with tea and a shared key give two truthy entries separately but one together.

Lean proves the generated merge equals scanning the concatenation for arbitrary chunks by tracking keys already seen. This preserves order for further composition. The model uses precomputed stable key and truth traces and makes no claim about independently executing an effectful Ruby block. Counts (a) 1, (b) 47, (c) 47, (d) unmeasured. How much key identity can be discarded for just one consumer, and can a distinguishing continuation certify that a proposed compression loses information?

## 57. Which continuations distinguish keyed one states?

Run `ruby key_probes.rb >/tmp/KP.lean && lean /tmp/KP.lean`. Each of n keys is absent, first false or first true. Use all 3^n canonical prefixes and continuations, one occurrence per present key. Round 56 justifies merging and order between distinct keys does not affect counts. Enumerate subsets of the empty suffix and all singleton key/bit suffixes, minimizing probe count while preserving the full response partition.

For one through four keys, 3, 9, 27 and 81 prefixes collapse to 3, 7, 15 and 31 classes. Every minimum suite uses all truthy singletons plus either empty or one falsey singleton. A false prefix at key A versus B has the same current result and counts. Appending true at A distinguishes them in Shop. Once two truthy keys have appeared, no continuation can restore one. With zero truthy and all keys seen the same permanent failure occurs.

Lean proves that agreement on empty and all true singletons is equivalent to agreement on arbitrary continuations under the stable scan model. This covers unbounded keys and repeated, reordered inputs. The bounded minimum search alone does not establish global minimum probe size. Counts (a) 1, (b) 47, (c) 47, (d) unmeasured. Which probes suffice for any, none, all and empty?

## 58. Do other predicates need the same singleton probes?

Run `ruby other_probes.rb >/tmp/O.lean && lean /tmp/O.lean`. Reuse round 57's entire probe universe and class comparison without fixing the bit. Empty always needs only the empty continuation and has two classes. Any and none choose empty plus each true singleton. All chooses empty plus each false singleton. A singleton of the opposite polarity can replace empty in the latter three suites. For one to four keys each of these three partitions has 3, 5, 9 and 17 classes. With four keys, even arbitrary Boolean probes need at least five observations to distinguish 17 classes, since four yield at most 16 signatures. The same bound applies to round 57's 31 classes.

Shop contrasts a false suffix under a previously true key with the same suffix under a new key for all. For none the truth roles reverse. Lean proves equivalence for arbitrary continuation lengths via the first occurrence of a target truth bit. Once present it persists, otherwise singleton responses identify exactly the blocked keys. Empty follows separately from ordered merging. This is right-context equivalence for precomputed key traces, with no corresponding claim for prepending. Counts (a) 1, (b) 47, (c) 47, (d) unmeasured. Are these signatures still sufficient for independently summarized middle chunks subject to both prepending and appending?

## 59. Does a prefix destroy the suffix-only compression?

Run `ruby middle_keys.rb >/tmp/Mid.lean && lean /tmp/Mid.lean`. For each free key, prefix all other keys with a uniform bit. Follow the middle chunk with nothing or the free key at either bit. Search the 15 pairs of these six context templates. Prefix masking tests a single key without reading internal Ruby state. Shop shows why a prefix matters. Truth at A and truth at B both guarantee any under all suffixes. A false prefix at A separates them.

For two, three and four keys the surviving suites distinguish all 9, 27 and 81 profiles. Any and none use false padding and compare no suffix with true. All uses true padding and compares no suffix with false. One has eight pairs on two keys but only two on three and four, the same pairs as any. Each chosen suite also permits replacing the empty suffix by the padding bit. Thus the 31 right-context classes of one on four keys cannot serve as interchangeable middle chunks.

Lean proves for each of these four observations on first-bit profiles that agreement under every left and right overlay is equivalent to pointwise equality, using the discovered probe pair. Assume left-biased overlay and profiles giving absence or one Boolean per key. Prefixing every other key is realizable for finite key universes. The model also permits infinite profiles. Counts (a) 1, (b) 47, (c) 47, (d) unmeasured. Can the same necessity be established with finite trace contexts over unbounded keys?

## 60. How many fixed application sites can the proved pairs reach?

Before each round read sigfactory-1690, including new comments and standing instructions such as [順番]. This measurement takes precedence over extending rules. The previous unmeasured entries reflected empty submodule directories. The four approved gitlinks were available as pinned Git objects. No application was started, loaded or modified.

From the repository root, after checking APPROVED_APPS.md and the four gitlinks, reproduce with a disposable directory or set root to verification/targets with the four pinned submodules present.

```sh
set -eu
root=$(mktemp -d)
for name in campfire codetriage lobsters writebook; do
  path=verification/targets/$name
  git ls-tree HEAD "$path"
  git init -q --bare "$root/$name"
  git -C "$root/$name" fetch -q --depth=1 "$(git config -f .gitmodules --get submodule.$path.url)" "$(git rev-parse HEAD:$path)"
done
ruby verification/experiments/rulefinder/reach_test.rb
ruby verification/experiments/rulefinder/reach.rb "$root"
```

Prism 2.3 parsed all 1,446 tracked regular Ruby files at the fixed revisions. Use app/ and lib/ as the primary scope (480 and 36 files respectively). Count a call site once at the outer call when its receiver is directly a call node. No template expansion, aliases, variable flow or inference from tests. Names alone are a broad screen. Across all Ruby files there were 39 name matches for the requested eight and 46 for the full inventory. Only the primary scope contributes to (d).

| Inventory | Name hits | Supported shapes in snapshot | Conditional on standard dispatch | Other unresolved | Outside shape | All premises verified |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Round 13 eight | 27 | 26 | 21 | 5 | 1 | 0 |
| Round 59 cumulative 47 | 31 | 29 | 21 | 8 | 2 | 0 |

Of the eight, where-first has 25 hits (21 conditional, four unresolved), where-last one unresolved, select-join one with a separator outside the no-argument sink. The other five have zero hits. The larger inventory adds one unresolved site each for uniq-one, map-any and reject-empty and a limited filter_map-first outside the endpoint rule. This is an audit of the observed shapes. The script conservatively leaves unhandled forms unknown. Shop controls include safe navigation, cyclic ancestry, a dynamic receiver, argument mismatches and non-code text.

The conditional gate requires a direct model constant, a same-application syntactic inheritance chain to ActiveRecord::Base, an explicit hash or string predicate and scalar endpoint, with no blocks or safe navigation. The rule returns an optional row, not a guaranteed row. The gate is a proxy. It assumes lexical resolution, standard relation behavior, typed rows and no dispatch replacement. Neither nominal ancestry nor syntax proves those premises. With no such assumptions, 26 and 29 shape matches respectively remain unverified. Zero completely discharged sites is a lower bound, not evidence of zero real applicability.

For (a) count one known pair. For (b) and (c), distinguish proof principles from instances relative to the explicit baseline. Of the first eight, five reuse the known two-contract composition and three share typed filtered lookup, hence one additional principle and seven further instances. For all 47, use a conservative coarse grouping: five composition instances, five filtered lookups, three flattened-position pairs, four retained-position pairs and thirty Boolean count pairs. Counting one first example per additional family yields four additional principles and 43 further instances for both (b) and (c). This is a reporting convention, not a theorem of independence or global novelty.

Frequency control over all primary direct call pairs, without filtering by proof success, gives params to [] 386, flash to []= 118, errors to add 88, [] to to_s 45, map to join 44, params to require 41 and where to not 40. These are syntactic counts only. Next investigate the most frequent pair first, checking the ticket again before starting.

## 61. When does a repeated params lookup exclude nil?

Checked sigfactory-1690 before starting. The most frequent adjacent pair is params followed by []. Run `ruby param_guards.rb >/tmp/G.lean && lean /tmp/G.lean` in the experiment directory and `ruby param_reach.rb "$root"` with round 60's pinned repositories. No application execution. The repository already models raw parameters and route segments in strong_parameters and route_parameters. This experiment studies a different premise, a branch on a previous read. It gives no scalar or string guarantee.

For each of direct truth, present?, blank?, nil? and negation enumerate 81 signed conjunctions over branch, normalized key equality, possible intervening replacement and symbol versus string spelling. These permit either polarity and irrelevant spelling. Require some covered examples and reject any nil result. In 200 Shop worlds per guard every unique minimal survivor requires the same normalized key and no replacement, ignoring spelling. Take true for direct and present?, false for the other three. On 392 held worlds per guard the respective coverage is 70, 28, 28, 84 and 70 with no nil. Fourteen nil?-false cases still return false. Mutating a successful read to nil defeats reuse. Arrays and hashes in the held set also defeat assuming a String.

Lean checks necessity and sufficiency for universal nil exclusion in a four-class abstraction. A different key or possible write permits arbitrary replacement. Assume stable normalized access, standard guards and normal dispatch. This is a worst-case guarantee, not necessity for a particular request. Static checking is separate from the proof. Eight synthetic source controls cover branches, blocks, arguments and intervening calls.

Of 386 direct name hits in the same primary scope, 385 have literal keys. Thirteen repeat the same literal in the matching branch of a simple guard, 372 lack that shape and one key is unresolved. All 13 still need flow evidence. None is the first evaluation of that branch under the conservative traversal, which stops at an earlier receiver or argument. This does not mean a write actually occurs. No site is certified. Cumulative (a) 1, (b) and (c) each 48 pairs relative to the explicit baseline, grouped as five additional principles including guarded reread and 43 other instances. (d) 42 shape matches (29 previous plus 13), 21 conditional model candidates, 21 otherwise unresolved, zero fully verified. Next by frequency is flash followed by indexed assignment, 118 sites. Does the expression expose the setter return or the assigned value?

## 62. Which type flows out of an indexed flash assignment?

Checked sigfactory-1690 before starting. Run `ruby flash_write.rb >/tmp/W.lean && lean /tmp/W.lean` and `ruby flash_reach.rb "$root"` in the experiment directory using round 60's snapshots. The second most frequent pair is flash followed by []=. Compare bracket assignment with explicit method invocation. Independently select receiver, key, right-hand side, setter return or nil for each syntax. These 25 projections include constant and syntax-insensitive rules. The synthetic setter stores the argument and can return an unrelated object.

With matching argument and return, four hypotheses survive. Across 64 training calls only the right-hand side for assignment and the setter return for explicit calls survive. All 144 held calls match by identity. Always using the setter return misses 60. For example a setter returning a symbol can receive a string. Lean proves arbitrary predicate transfer under the supplied normal evaluation stack model, which saves the operand for assignment and discards the method result. This does not verify the Ruby VM. The result concerns expression values, not persisted flash contents or the setter signature. No specific receiver class or dispatch identity is needed for a normally completed simple assignment.

Of 118 direct primary sites all are ordinary single-key assignments. The expression type follows the right-hand side in all 118 under normal language semantics. Plain or interpolated strings give 101 concrete String results, leaving 17 right-hand types unresolved by this narrow checker. Of the 101, 88 are non-final statements in a statement list, so only 13 remain after excluding immediately discarded results. Of the 17 unresolved, 14 are likewise discarded. The remaining 16 total are an upper bound on potentially useful expression sites, not inferred signatures. Prism controls distinguish explicit invocation and an unknown right-hand type.

Cumulative (a) 1, (b) and (c) each 49 pairs, six additional principle families including assignment value flow and 43 other instances. (d) 160 shapes across the pinned primary scope, 101 concrete literal results under normal Ruby evaluation, 21 further conditional Rails candidates and 38 unresolved. Of the 101, only 13 survive the immediate-discard screen. No application execution or product change. Next by frequency is errors followed by add (88). Can we separate ordinary return, exception and unknown receiver semantics?

## 63. Does errors followed by add require append identity for its result type?

Checked sigfactory-1690 before starting. Run `ruby error_chain.rb >/tmp/E63.lean && lean /tmp/E63.lean` and `ruby error_reach.rb "$root"` in the experiment directory with round 60's pinned repositories. This third-ranked pair is already described by the product model_errors and error_add contracts. Treat it as a rediscovery even though absent from the narrower 850df838a chain comparator.

Use 729 signed conjunctions per target, varying errors dispatch, add dispatch, factory fidelity, append identity, strict truth and symbol attribute. This separates a normal typed result, a typed result identical to the appended object, and an exception. Training on 64 synthetic Shop calls gives one formula each. Both dispatch facts, the factory and falsey strict suffice for a normal typed result. Appending a duplicate defeats identity alone. Under both dispatch facts strict raises regardless of append identity. Held calls vary attributes and strict values including zero, which is truthy. Across 144 calls all three predictions agree, with 6 typed, 3 identical typed and 24 exceptional. Lean proves equivalences in the supplied mutation model where bad dispatch returns a foreign value. This is not universal necessity for Ruby overrides. Assume successful argument preparation, factory completion and no other control transfers.

The four-app primary scope contains 88 direct shapes. Of these 56 are local instance reads on syntactically traced Active Record classes without a detected errors override or direct assignment on that path. Standard library contracts and dispatch remain assumptions. Eight of these 56 results are immediately discarded, leaving at most 48 potentially used. Another 32 sites need receiver evidence. Shop checks implicit, foreign and overridden receivers. No runtime confirmation.

With the fixed explicit comparator (a) 1, (b) and (c) 50 pairs, six additional principles and 44 further instances. Under the broader product comparison move this one pair to known, yielding two known and 49 additional pairs by that adjustment alone. (d) across the 50 pairs is 248 shapes, 101 literal results under Ruby evaluation, 77 conditional candidates and 70 unresolved. Next by frequency is [] followed by to_s, 45 sites.

## 64. When does indexed access followed by to_s give String?

Checked sigfactory-1690 before starting. Run `ruby index_text.rb >/tmp/T64.lean && lean /tmp/T64.lean` and `ruby index_text_reach.rb "$root"` with the same four snapshots. The fourth-ranked pair has 45 hits. Search all 2,187 signed conjunctions over possible hit, possible miss, text fidelity on non-nil hits and custom defaults, plain nil default, safe navigation and an additional possible stored nil. Cover failures with a minimum set of inclusion-minimal conjunctions. Both hit and miss may occur across executions. A hit includes a non-nil possibility, possibly also nil. Custom defaults in this abstraction are non-nil.

The initial six-bit grammar missed a stored nil on safe navigation. For example a present key with nil gives nil via safe navigation but an empty String via ordinary dispatch. A custom to_s returning 42 also defeats unconditional conversion. With the seventh bit, 96 feasible panels give four failure clauses: possible hit with bad conversion, possible hit with stored nil and safe navigation, possible miss with bad custom default, or possible plain miss with safe navigation. Held payloads include false, array, hash, float and text. All 96 panels agree, 35 safe. Lean proves the learned cover equivalent to universal String output under the supplied conversion and dispatch model. No claim that every Ruby to_s obeys this contract.

All 45 primary sites have ordinary single-argument access and no-argument conversion. Of these 29 have implicit params and a symbol in controller files. Count these separately as conditional on standard request lookup with nil default and String-producing conversion for every non-nil value. The path and spelling alone do not verify controller ancestry, receiver identity or conversion. The other 16 require additional evidence. Five synthetic syntax controls check receiver and overload restrictions. The site unit is the outer call, distinct from an inner params lookup.

Fixed comparator counts (a) 1, (b) and (c) each 51 pairs, six additional principles and 45 other instances of which errors-add is known in product contracts. (d) 293 shapes, 101 concrete literal results, 106 conditional and 86 unresolved. Next audit the fifth-ranked known map-join pair (44 sites), separately from new pairs.

## 65. How much of the known map-join gate was rediscovered?

Checked sigfactory-1690 before starting. Run `ruby join_reach.rb "$root"` in the experiment directory using round 60's pinned repositories. Repeat `ruby search.rb >/tmp/Recheck65.lean && diff Rules.lean /tmp/Recheck65.lean && lean Rules.lean`. The generated proof is unchanged. This is a reach audit with the original grammar frozen. The comparator combines the syntactic portions of Arrays.operation and Consumers.gate at 850df838a. Neither count measures actual propagation to a signature.

Of 44 direct primary hits, eight have a literal block and no separator (18.2%). Another 24 have a literal block and string literal separator. The other 12 use a symbol block and string literal separator. All pass the broader syntactic screen. None of the eight original sites has a literal array receiver and all eight need dispatch evidence. No block contains a syntactic break. This screen conservatively rejects even nested breaks. Eight Shop controls include a break, dynamic block, safe navigation and dynamic separator. The prior counterexample of a substituted join returning 42 still applies. The abstract theorem does not establish the additional syntax contracts.

Known pair only. (a) 1, (b) and (c) 51 pairs, six additional principles and 45 further instances on the fixed comparison. (d) unchanged at 293 shapes, 101 concrete literal results, 106 conditional and 86 unresolved. The eight known shapes are separate. Next by frequency is params followed by require (41). Does success imply a scalar or merely exclude particular blank inputs?

## 66. What may a successful params.require return?

Checked sigfactory-1690 before starting. Run `ruby require_key.rb >/tmp/R66.lean && lean /tmp/R66.lean` and `ruby require_reach.rb "$root"` in the experiment directory. Pair six by frequency. The existing strong_parameters premise for ActionController::Parameters#require supplies the single-key semantics (present or false). This is not expect. The experiment learns which static input alternatives can support each result family. It does not discover the framework implementation.

Supply eight classes spanning nil, false, blank text, empty list, empty nested parameters, other present scalar, populated list and populated nested parameters. Shop uses hashes as nested stand-ins. For each of six outcome questions try all 256 masks of input classes. Predict possibility by nonempty intersection, allowing even an impossible outcome. All 255 nonempty sets of alternatives train the masks. Replay the same sets with string keys and changed representatives including whitespace, zero, a list containing nil and a nested false value.

Each outcome has one survivor. In the replay 240 panels allow success and 240 allow failure, possibly both. A scalar is possible in 192 and a container in 192. False survives in 128, nil in zero. A success may be a container exactly when a populated list or populated nested parameters is possible. For example a list containing only nil still succeeds. An array of keys invokes a different overload, even an empty key list can return an empty list. Lean verifies all six generated equivalences for arbitrary lists of abstract input alternatives under ordinary single-key semantics. No custom blankness or equality, override, or additional exception path is modeled.

All 41 primary direct pairs use an implicit params read, one symbol and no block. All 41 pass the syntactic controller ancestry check without a detected params override. These are conditional non-nil results under the stated framework and request assumptions. The static check supplies no per-key input class restriction. None can be labeled scalar by this evidence alone. Three Shop syntax controls exercise ancestry, array keys and override rejection.

On the fixed comparator (a) 1, (b) and (c) 52 pairs, six additional principle families and 46 other instances. Count this as another guarded read, with known framework semantics. (d) 334 shapes, 101 concrete literal results, 147 conditional candidates and 86 unresolved. Next by frequency is where followed by not (40). Does the intermediate receiver follow the same contract as a filtered collection?

## 67. When does where.not exclude a nullable projection?

Checked sigfactory-1690 before starting. Run `ruby where_not.rb >/tmp/W67.lean && lean /tmp/W67.lean` and `ruby where_not_reach.rb "$root"`. The seventh-ranked pair uses zero-argument where, a chain builder, distinct from the predicate-bearing where of round 6. The repository already handles several relation shapes. Here the target is a field refinement on retained rows, conditional on SQL semantics.

On rows with a null target field, supply the SQL truth of a target predicate and the conjunction of its siblings (true when absent). Search 729 signed conjunctions over whether either component can be true, false or unknown. A Boolean-only panel leaves 16 exact rules. Across 49 nonempty rectangular three-valued panels, nine exclude null and one rule survives. Neither component may ever be false. All 511 nonempty subsets of the nine paired outcomes agree, including correlated subsets, with 15 safe. Lean proves the equivalence for arbitrary lists, including empty, and transports the result to nonempty Option values on retained rows. Shop controls cover IS NULL and ordinary equality. A false sibling retains a null row in both cases under negated conjunction. This assumes SQL NOT over the entire conjunction, no subsequent null introduction and faithful projection. No claim about overridden Ruby getters or object types across all records follows.

Of 40 name hits, 38 take one keyword hash. Eight single nil tests and eight single literal scalar candidates support the rule conditional on column resolution, ordinary SQL equality or IS NULL compilation and the projection contract. Twenty have other operands, two have multiple keys, two are outside this hash shape. Seven synthetic syntax checks include splats and argument-bearing where. No unconditional field certification.

Fixed comparator (a) 1, (b) and (c) 53 pairs, seven additional families including three-valued null exclusion and 46 further instances. (d) 372 shapes, 101 concrete literal results, 163 conditional and 108 unresolved. Next by frequency is require followed by permit (35). Does a successful first call suffice to justify the second receiver?

## 68. When is a require result a usable permit receiver?

Checked sigfactory-1690 before starting. Run `ruby permit_chain.rb >/tmp/P68.lean && lean /tmp/P68.lean` and `ruby permit_reach.rb "$root"`. The eighth pair reuses round 66's eight possible input classes. Search 6,561 signed conjunctions on class membership, allowing exclusion, requirement and omission. The target requires both a possible populated parameter object and no successful require that returns a different kind. This separates safe receiver dispatch from a vacuous proof on paths that always raise.

Across 255 nonempty panels only one conjunction survives. Require a populated bag alternative and exclude false, other present scalars and populated arrays. Missing and blank inputs may raise before permit. The same 16 of 255 panels qualify when changing the key spelling, values and field selection. This is a representative change with the same abstract coverage. Shop distinguishes false and [1] from an accepted object and shows a populated input can produce an empty permitted object. Lean proves the exact receiver criterion and transfers a supplied normal permit result contract. The witness means require can reach the second call in the model. It does not force permit to complete or certify any permitted field.

All 35 primary pairs are implicit params with a single symbol to require. Thirty permit calls take only symbols, four also use keyword hashes and one has a dynamic filter. Five synthetic syntax controls include array keys and a foreign receiver. None of these syntactic matches establishes the permitted input alternatives. All 35 remain unresolved by this screen, even though their inner require reads also occur in round 66. The outer calls are separate result positions.

Fixed comparator (a) 1, (b) and (c) 54 pairs, seven additional families and 47 other instances. (d) 407 shapes, 101 concrete literal results, 163 conditional and 143 unresolved. Next by frequency is joins followed by where (33). Does a join preserve the model type even when it changes multiplicity?

## 69. Can an inner join duplicate rows without losing the model type?

Checked sigfactory-1690 before starting. Run `ruby join_rows.rb >/tmp/J69.lean && lean /tmp/J69.lean` and `ruby join_rows_reach.rb "$root"` using round 60's snapshots. For pair nine assume the query returns base rows, one per matching partner passing the predicate. Enumerate 256 forbidden subsets of the eight possible base typing, partner typing and predicate truth combinations. This allows either side or both to matter. The projection semantics are supplied.

Ten single-base examples with zero or one partner leave mask 10. Only surviving pairs with a mistyped base matter, independently of partner typing. On 1,764 two-base examples with up to two partners each, output shrinks in 756 cases, stays the same size in 624 and grows in 384. In 343 the output is typed even though not all bases were typed. A typed base with two untyped passing partners yields two typed results. A mistyped base with one typed passing partner defeats a partner-only rule. Lean proves the exact criterion and the sufficient typed-base corollary for arbitrary lists. No uniqueness, SQL ordering or dispatch proof follows.

Of 33 primary sites, two argument-free where calls build a chain object and are outside this projection. Seven of the 31 remaining sites have a direct model constant with traceable Active Record ancestry and symbol joins. Count these conditional on standard dispatch, association resolution and faithful model projection. The other 24 require additional evidence. Four Shop controls cover the excluded overload, unknown receiver and raw join. Fixed comparator (a) 1, (b) and (c) 55 pairs, seven additional families and 48 other instances including this reuse of flattened selection. (d) 438 shapes, 101 concrete literal results, 170 conditional and 167 unresolved. Next, tied at 32 sites, take [] followed by == before [] followed by present? in the sorted frequency list.

## 70. What does a truthy indexed comparison prove about the value?

Checked sigfactory-1690 before starting. Run `ruby index_compare.rb >/tmp/C70.lean && lean /tmp/C70.lean` and `ruby index_compare_reach.rb "$root"`. Pair ten has 32 hits. Classify the result of the lookup at the instant of comparison. Assume normal NilClass equality, allowing any truth result on every non-nil receiver. Search all 16 subsets of the four observable combinations of right-hand nilness and branch truth, including both polarities and constants.

Ten Shop calls leave mask 6, confirmed on 48 held calls (16 in guaranteed non-nil cells). The branch must disagree with right-hand nilness for universal nil exclusion. This includes a falsey comparison against nil. A missing key compared to nil can succeed. Equality with a string can return a symbol from a custom receiver, and even integer zero compares equal to float zero. Neither Boolean result type nor type identity is implied. Lean proves the exact criterion for all possible answer bits. Reusing the result on a subsequent read still requires stability.

Of 32 primary sites, 31 pass the single-index ordinary-call screen. In 24 the right-hand literal is non-nil. Nine of those are direct branch predicates, the other 15 would need context tracking to exploit the implication. Seven more simple sites lack literal evidence. Four Shop controls check nil, dynamic operands, a direct condition and safe navigation. No site establishes a stable reread by this test.

Fixed comparison (a) 1, (b) and (c) 56 pairs, seven additional families and 49 other instances, grouping this with branch refinements. (d) 469 shapes, 101 concrete literal results, 194 conditional candidates and 174 unresolved. The 24 new candidates count conditional operand refinements, not unconditional expression types. Next in frequency order is [] followed by present? (32).

## 71. Which untyped product slots could a rule actually change?

Checked sigfactory-1690 before starting. Reset the outcome metric as directed. Credit only distinct new return, formal parameter or instance variable types, excluding existing product types and discarded expressions. Keep fully checked and explicitly conditional results separate. Previous site counts do not constitute slot evidence. No existing rule yet has a validated slot replacement under this protocol, giving a certified lower bound of zero in both categories. The four-app baseline is incomplete, so neither zero is a claim about all available gains.

Use the four round 60 pins, app/ and lib/ only. Product reference is main 3dbed2910aadbe901844f1289bf33ec6cc2dd7ee, Actions run 52377054546. The run as a whole failed. The three signatures artifacts include both default and full outputs. Check the gitlinks at the product ref before use. In a private directory save signatures-codetriage, signatures-writebook and signatures-lobsters ZIPs as ct.zip, wb.zip and lo.zip (artifact IDs 18085368752, 18086723567 and 18092605026). Extract only full/untyped.jsonl to the corresponding stem plus .jsonl. Run `ruby slot_rank_test.rb` and `ruby slot_rank.rb "$root" "$private"` in this experiment directory. The regular targets workflow omits the fourth project and Samples retains only aggregates. No corresponding signatures-campfire artifact was listed. A matching cf.zip and cf.jsonl can fill the gap. Do not substitute a zero count for missing product evidence.

Intersect syntactic slots with full application untyped subjects. Exclude named concrete types in either signature set. The default diagnostic alone lacks parameter and field rows. Subject and RBS matching are lexical, incomplete for aliases, unnamed arguments and reopened definitions. Require a stronger check before crediting any result. The three matched inventories together leave 358 returns, 240 arguments and 168 fields for screening. The remaining source-only inventory has 796, 433 and 121 respectively before any product subtraction. No private slot tables are tracked.

The ranking grammar traces receiver chains in return positions, explicit returns, field RHSs and positional or keyword actuals to possible formals. Non-final standalone calls do not contribute their expression type. Name matching for explicit receivers overapproximates targets. Count a slot once per pair regardless of repeated occurrences. This is an optimistic ceiling within the indexed edges. Other producers, wrappers, dynamic dispatch and ambiguous calls may block it. Missing local flows, inherited calls, complex exits and transitive effects mean this is not an upper bound for arbitrary Ruby programs.

| Pair | Product-matched upper screen | Additional source-only ceiling | Combined optimistic screen |
| --- | ---: | ---: | ---: |
| params to [] | 21 | 12 | 33 |
| params to require | 0 | 13 | 13 |
| map to join | 5 | 7 | 12 |
| require to permit | 0 | 12 | 12 |
| errors to add | 0 | 11 | 11 |

No other indexed pair reached ten. For params to [] the matched 21 comprise one return, twelve arguments and eight fields. Seventeen are direct. Only one return or field passed the single-expression prefilter. For comparison cache to fetch reaches eight and is deferred. The Shop test checks ignored standalone results, repeated branches, three slot kinds and typed subtraction. Next, batch the five above under common producer coverage tests. Resolve the missing baseline before treating any fourth-project slot as new. Reference counts remain 56 pairs, seven additional principles and 49 other instances.

### Round 72 — Can the upper screen survive whole-slot checks?

Run ruby slot_batch.rb with the same two private roots as round 71, both slot tests and lean Rules.lean. All passed. All five pairs reaching ten share one screen. The existing positive-conjunction search regenerated the identical Lean file (six axiom-free results). No grammar growth. A zero-argument or literal-separator join uses the same normal-result sink premise, already present in the 850df838a comparator. This replay does not synthesize contracts for uncovered operations.

Of 26 matched targets, the first missing obligations in descending order are caller coverage (12), write coverage (9), actual dispatch and ordinary control (4), and return coverage (1). The first group includes speculative same-name edges. The four have explicit unknown signatures and a unique direct tail with a literal separator. Assuming correct lexical identity, all normal exits through that tail, array-producing map dispatch, ordinary block control and standard Array join dispatch, map_join gives String for each. Lean checks composition, not Ruby dispatch. A break replacing the collection with an object whose join returns 42 defeats unconditional transfer. Seven more tails lack the fourth product comparison and earn nothing.

These four are known-pair controls. Novel-only matched lower bounds stay A 0 to 0 and B 0 to 0. Reference 56 pairs (seven additional principles, 49 other examples). Next test whether any of the twelve parameter candidates survives receiver and all-caller checks before investing in parameter value contracts.

### Round 73 — Does a matching argument cover its callers?

Ran ruby caller_screen.rb with the round 71 roots and the caller_screen, slot_rank and slot_batch tests. Unchanged grammar and denominator. Reuse the binder to collect input witnesses. Demand a direct non-safe pair, one definition by name, every same-name call accounted for, and syntactic self or constant alignment. This intentionally rejects possible unrelated calls. Even passing cannot establish dynamic dispatch, defaults or external caller closure. A second literal argument in the Shop control defeats single-witness reasoning.

Of twelve matched params to [] parameters, four first failed definition uniqueness, four had other inputs or same-name calls, and four lacked receiver evidence. Two constant matches were in the second group. Of six uncompared parameters one was indirect, four lacked receiver evidence and one passed syntax alone. No new theorem or signature. A 0 to 0, B 0 to 0 for matched projects. Reference 56 pairs, seven additional principles and 49 other examples.

Three flat rounds show how speculative binding inflated the leading screen. Move to params to require (13 source-only). Check whether the enclosing consumers actually preserve the proposed result before searching, and keep product comparison as a separate obligation.

### Round 74 — Which operation owns the return?

Run ruby terminal_screen.rb with the round 71 roots and terminal_screen_test.rb. Follow each unique syntactic tail inward to the nearest matching pair. Keep suffix order and reject safe navigation. The Shop controls include an ignored result, early exit and a two-call suffix. This is a screen only. No grammar or proof changes.

All 13 params to require slots lack product comparison. One ends there, ten end at permit, one continues through permit, compact and merge, and one lacks a unique call exit. The ten are the same ten direct require to permit tails, so never add these counts. All ten use one symbol key for require and no blocks on either operation. Nine use only symbol filters and one also uses a keyword hash. Splitting by filter syntax would hide the common ten-slot opportunity. All eleven errors to add slots fail the exit screen. The artifact query for signatures-campfire still returned zero.

Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles plus 49 examples. Next test whether normal completion and dispatch contracts can cover both filter shapes uniformly, including a non-parameter value returned by require. Keep all ten uncredited until product comparison.

### Round 75 — Is normal completion of the filter a new rule?

Run ruby shipped_screen.rb with the pinned source root, shipped_screen_test.rb and terminal_screen_test.rb. Verified that lib/sigfactory/ends/call_shapes.rb and trees.rb match 3dbed29. Compare the exact AST tail to the shipped scanner's accepted definition and call lines. Across all four raw source inventories 26 of 26 such terminal chains match (24 without keyword hashes, two with). This superset includes all ten round 74 candidates, nine plus one. The 26 are a control outside the score denominator. Recognition does not establish the product's receiver check or actual signature emission.

The shipped rule already uses normal completion to exclude non-responding parameter values. Both filter shapes need the same restricted value domain, exclusive responder and standard implementation obligations. A foreign object answering permit with an integer defeats exclusivity for either shape. The synthetic test witnesses failure only. No grammar, search or Lean expansion for this handwritten rule. The ten also lack the fourth product baseline. Matched lower bounds remain A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples.

The original five leaders now have caller, exit or prior-art screens. Next measure how many additional distinct product-unknown slots are hidden behind a straight-line local assignment before choosing any new pair. Preserve the original ranking as a separate control and deduplicate by slot.

### Round 76 — What did local temporaries hide?

Run ruby local_rank.rb with the same private roots. The original ranker still supplies the control, pool and binding. For the extra screen only, link later reads to a unique top-level local assignment in a statements body. Follow alias chains and calls on those reads, skipping nested scopes and rejecting competing local writes. This estimates opportunity only. It does not certify control flow, mutable state, dispatch or caller coverage. The six slot and screen tests passed, including shadowing, discarded results, reassignment, aliases and all three slot kinds.

Across the three product comparisons, 41 distinct slots gained a pair edge. Subtracting every slot with any prior edge leaves 27 previously absent slots (17 returns, four arguments, six fields). The fourth source-only inventory gained edges at 29 distinct slots, 17 previously absent (nine returns, four arguments, four fields). No addition to the score. Among 99 changed pairs the largest incremental reach was four. The only changed pairs reaching ten overall were params to require (0+3 matched and 13 unchanged uncompared) and require to permit (0+2 matched and 12 unchanged uncompared). No new pair crossed ten.

A 0 to 0 and B 0 to 0 on matched projects. No grammar or theorem change. Reference 56 pairs, seven additional principles and 49 examples. Next measure a distinct syntactic relationship, an inner call supplying an argument to an outer call whose result reaches a slot. Keep argument position, exclude discarded outer results and report overlap with receiver chains before any search.

### Round 77 — Does argument position reveal a new leader?

Run ruby argument_rank.rb with the round 71 roots. Argument, local and slot rank tests passed. Index an inner call by outer operation and zero-based argument position or literal keyword, retaining local aliases. Skip attribute writes, ambiguous keyword sets and arguments from a splat onwards. Require an outer result on an indexed path. The Shop test includes repeated writes, discarded calls and ambiguous arguments. No rule grammar changes.

Of 117 matched slots, 46 overlap receiver screens and 71 are new to the index (52 returns, one parameter, 18 fields). Of 232 uncompared slots, 64 overlap and 168 are new (138 returns, ten parameters, 20 fields). Two of 331 keys reached ten. In decreasing gross reach:

* Indexed lookup into find at position zero reaches 19 (three matched fields and 16 uncompared). Only nine are outside the prior screens, one matched. All use params lookup and one argument without a block or safe navigation. Ten have call receivers and nine have constant receivers. Neither establishes dispatch. Only four fields have one recorded write ending in find, including one matched. None of eight returns has a unique direct find tail.
* A URL helper into redirect_to at position zero reaches ten uncompared returns, all outside prior screens. Eight have a unique direct tail. A helper result may be irrelevant to the outer return type.

These are opportunities only. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. Next audit the two leaders together for alternate exits, conditional writes and whether the outer result even depends on the inner type before search.

### Round 78 — Is the inner argument necessary?

Run ruby argument_paths.rb with the round 71 roots and both argument tests. Keep round 77 slot keys. For first positional arguments classify unique exits, simple assignment results, explicit returns, nested writes and competing writes. The Shop controls include ||= and a conditional field assignment. This refines coverage only. No new rule or proof.

* Indexed lookup into find: eight uncompared returns end with a plain field assignment whose RHS matches. Ruby returns that RHS normally. Four fields have a single indexed standalone write (one matched), seven have competing writes (two matched), with at least one different expression each. The twelve simple slots include distinct return and field targets even when they share an expression. A standalone write does not establish initialization before every read. The shipped signatures.rb key overloads distinguish scalar from array IDs for a single key. An array of IDs defeats a record-only conclusion. Composite keys, dispatch, model and ID domain remain open.
* URL helper into redirect_to: eight direct returns, two if tails, all uncompared. The shipped controller_results.json overload gives Integer for accepted options including String, Proc and Array, with an untyped fallback. Argument evidence can enable this existing overload. A URL helper is not uniquely necessary and its name alone proves neither option type nor actual dispatch. No new rule credited.

Three flat rounds. Move past raw argument nesting to the question of whether an argument class can be established statically for the twelve simple find targets. Measure before synthesis, including how many have evidence for a single key and scalar input. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples.

### Round 79 — Are single-key and scalar-ID premises visible?

Run ruby key_screen.rb with the round 71 roots. Read db/schema.rb from each pinned tree as text. The key and argument path tests pass. A simple constant with a top-level record subclass, no detected table or key setter, and one conventional create_table line is a hint only. Inflection, inherited overrides, runtime schema and actual dispatch remain unchecked. Reject missing tables, explicit primary keys and disabled IDs in the control. No grammar change.

All twelve simple slots use a raw symbol lookup on params with no conversion at the argument. No local expression establishes a scalar. The same lookup syntax permits a list, so even conventional key evidence would not select the single-record overload. Route constraints and earlier guards are outside this screen. Seven receivers are calls (including the only product-matched slot). Five have conventional model and table hints, all uncompared. Eleven lack the fourth product signature, still absent from the artifact query. These blockers overlap. No slot has both premises verified.

Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. Defer the single-record specialization. For the ten-round review, measure the residual product-unknown pool after the receiver, local and argument screens by slot kind and exit form. Decide which missed flow to rank next without merging unrelated small pairs.

### Round 80 — Ten-round review, which slots have no pair?

Run ruby residual.rb with the same pinned roots and product artifacts. All ten slot and screen test scripts passed. Partition each pool once by first hit, preserving the round 71 denominator. An edge is an optimistic candidate, never evidence of a type.

| First screen | Returns | Parameters | Fields | Total |
| --- | ---: | ---: | ---: | ---: |
| Receiver | 150 | 26 | 72 | 248 |
| Additional local | 17 | 4 | 6 | 27 |
| Additional argument | 52 | 1 | 18 | 71 |
| No edge | 139 | 209 | 72 | 420 |
| Matched pool | 358 | 240 | 168 | 766 |

The fourth source-only control partitions into 344, 17, 168 and 821 respectively. Do not add those to the matched counts. Residual returns include 23 block calls, 23 explicit-receiver calls without blocks and 20 if tails. Of 72 fields, 38 have one local-read RHS. Of 209 parameters, 108 have no indexed caller witness. A same-name local appears as receiver of one distinct operation for 51 and at least two for 25. These counts can include shadowing and reassignment. Of the 76 with receiver uses, 45 have a syntactic caller witness.

Review of rounds 71–80: no progress toward 40 on the measured lower bound. Matched A 0 to 0 and B 0 to 0. The three forward screens reached 346 distinct slots, but prior art, competing inputs and absent dispatch evidence prevented credit. No new grammar or theory this round. Reference 56 pairs, seven additional principles and 49 examples.

Change the question to which incoming calls feed a parameter used as a receiver, retaining the formal position and requiring a local binding check. Rank distinct slots before synthesis. A use alone cannot justify a nominal type. Preserve the separation between caller evidence and use constraints, without solving the global graph.

### Round 81 — Do producer and parameter use pairs concentrate?

Run ruby parameter_pairs.rb with the round 71 roots. The parameter_pairs and residual tests pass. Keep formal position or keyword, require a unique indexed definition for that owner and method, and restrict receiver reads to depth zero outside nested scopes. Reject syntactic local writes anywhere in the body, argument splats, ambiguous keyword sets and assignment calls. The Shop controls cover shadowing, a conditional rewrite, a discarded operation and both argument forms. This is still an optimistic same-name caller binding. It does not prove dispatch or use coverage.

Of 45 residual matched parameters with a caller witness and same-name use last round, 16 have a call producer and a surviving use. Five have an operation whose result is itself indexed by flow (including resolved local expressions). The two other matched parameters with candidate pairs outside the residual have no such operation. The fourth source-only pool contributes nine residual and five overlapping parameters after that filter, down from 27 and 16 respectively. Do not infer that every excluded operation is discarded. Nested consumers beyond the indexed paths may be missed.

Across 27 position-specific keys the maximum is two distinct slots, at most one matched. Defer all. No grammar or proof changes. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. Next measure terminal calls within blocks paired with the enclosing operation, starting from the 23 residual matched block-call returns. Separate operations that consume the block value from those ignoring it before search.

### Round 82 — Can a block result supply a missing type?

Run ruby block_rank.rb with the round 71 roots. Block and residual tests passed. Record only direct final calls of literal blocks on indexed outer results. Ignore assignment calls and separate bodies with explicit control transfers conservatively, even in nested scopes. Deduplicate by slot and ordered pair. The screening labels describe standard operation semantics under normal dispatch, never established from a name. Keep unknown consumers separate and do not treat predicate tests as element type transfer. No new grammar or theorem.

Of 23 unmatched-by-path returns in the matched inventory, eight lack a plain call tail, two have control transfers and thirteen have unknown consumer semantics. Across all four pools, the ten value-consuming keys reach at most three slots each (one matched), eight predicate keys at most two (one matched), and sixty unknown keys at most five (five matched). Ten ignored-result keys reach at most two each and are excluded. No key reaches ten even before proving dispatch. Defer all.

Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. Next measure the two result-producing arms of conditional expressions as a pair, starting from the twenty residual if returns. Require both arms to yield a call and count a shared destination once. Keep missing else and control transfers separate.

### Round 83 — Do alternate producers converge on the same slot?

Run ruby branch_rank.rb with the round 71 roots. Branch and residual tests passed. For indexed if, unless and ternary expressions require a direct call in both terminal positions. Group by the unordered method names because swapping arms preserves the possible result set. Count each destination once per pair. Separate missing alternatives, elsif, transfers, safe navigation and noncall tails. An inner conditional can supply an edge without covering the entire enclosing method. Tests include reversed writes and a discarded expression.

Of twenty residual matched if returns, four have a pair, six lack an alternative, six lack two ordinary call tails and four have elsif. The residual definition already excludes explicit returns. Across all matched paths, twelve distinct slots have pairs (nine returns, two fields, one parameter). Four are outside the round 80 screens. The fourth source-only inventory contributes 44 returns, 19 outside those screens. The 52 keys reach at most two slots each, at most one matched. Defer all. No grammar or proof change.

Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. Three flat rounds: the parameter, block and branch screens each fragmented into small keys. Move to the 38 residual fields written from a local read. Measure which read a formal and have a caller supplying a call result, paired with a subsequent operation on the field in the same method. Keep this a bounded local screen and do not count assignments as a second operation.

### Round 84 — Does a field preserve a producer and a later operation?

Run ruby field_pairs.rb with the round 71 roots. Field, parameter and residual controls passed. Require a single indexed local-read write, a standalone assignment from an unreassigned required positional or named keyword formal, and a later direct receiver operation in the same method outside nested scopes. The operation must itself reach an indexed slot. This excludes an unused expression and the ignored initialize result. Keep exact textual constant new to unique initialize matching as a separate optimistic input supplement. It changes neither the product pool nor earlier ranks and cannot prove runtime dispatch.

Of 38 residual matched fields, four fail the formal link, twenty link to constructor parameters and fourteen to other parameters. Seven have incoming call candidates under the original binder. Five of those have later receiver calls but none has an indexed operation result. Only one of the twenty constructor fields has such a result. Adding constructor matching supplies seven more matched input candidates and four uncompared ones, still missing that one result. Across all four inventories no pair passes both ends of this screen. This is not evidence that the fields are unused elsewhere.

Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. No grammar or theorem change. Next measure the gap in the original parameter binder for constructors across the entire pool. Rank adjacent call pairs already present in actual arguments to new, deduplicating parameter and field destinations separately. Do not require later field use for this distinct input-only measurement.

### Round 85 — What reaches constructor inputs and copied fields?

Run ruby constructor_rank.rb with the round 71 roots. Constructor and field controls passed. Reuse the exact textual constructor binding from round 84. Follow adjacent receiver operations in the incoming expression, including resolved locals. Independently intersect the formal and its single indexed direct field copies with the existing pool. A typed formal need not exclude a still unknown field. The test checks this distinction, repeated calls, keyword and positional inputs, splats, a different class and local forwarding. This screen measures input reach alone, with no claim of full caller or write coverage.

Of 17 matched destinations reached by any call input, five of ten parameters and five of seven fields have adjacent calls. All ten were outside the round 80 screens. The fourth source-only pool has one such parameter of eight and no such field of four. Ten ordered pairs gained at most two slots each. Only params to [] already passed ten and gained a slot (21 to 22 matched, twelve uncompared). No other changed key reaches ten after union with round 76. Do not combine these distinct pairs for synthesis.

Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. No grammar or proof change. Next measure whether the leading params to [] group has enough literal-key reads with local scalar checks to justify a common guard search. Include all 34 destinations in the control, distinguish direct results from wrapped uses and do not infer scalarity from a key name.

### Round 86 — Do local type tests justify a scalar lookup?

Run ruby lookup_screen.rb with the round 71 roots. Lookup and constructor tests passed. Reuse the round 85 union of receiver, local and constructor edges. Count a slot as direct if any witness delivers the lookup without another receiver operation. Test all witnesses for literal symbol or string keys. Overapproximate scalar checks anywhere in the enclosing method with is_a?, kind_of?, instance_of? and case equality against six scalar classes, including resolved local aliases and repeated literal keys. A check may concern another read, be later in the text or fail to dominate. The test deliberately retains these as leads only.

All 34 slots have literal keys. Matched: 18 direct and four wrapped only. Uncompared: five direct and seven wrapped only. Exactly one matched return has a candidate class test. Private AST inspection found a later is_a? on a different read, so the screen establishes no scalar facts. A repeated lookup after mutation need not fetch the same object. No specialization or proof expansion. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples.

Next measure how many of the same 34 lookup destinations have a corresponding path segment in statically identifiable routes. Keep possible route evidence distinct from all-route coverage, request mutations and product output. No type follows from a key spelling.

### Round 87 — Can path segments constrain lookup results?

Run ruby route_screen.rb with the round 71 roots and both route and lookup screen tests. Parse pinned config/routes.rb as text only. Match the controller and method containing the read, not the destination owner. Treat one matching witness as a lead. The screen recognizes literal resources, simple namespaces, conventional nested parent keys and explicit HTTP paths with literal to targets. It approximates inflection and cannot settle scopes, callbacks, helpers, dynamic DSL, optionals, overrides or request writes. The control with two routes to one action shows why a possible segment does not cover all requests.

Of 22 matched destinations, 19 had no mapped action and three had mapped actions without a matching segment. Of twelve uncompared destinations, eleven had no mapping and one was possible. Unmapped is not evidence of absence. No all-route proof. The product already has RouteReach for required segments with runtime route facts. This limited static check is not a new principle. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. No grammar extension.

Three flat rounds. Leave lookup specialization. Next stratify the unchanged 766 matched slots by product-reported reason and overlap with existing pair screens. Find the largest group where a missing call result actually blocks the slot before choosing the next relationship. Do not treat diagnostic categories as pairs or combine subthreshold keys for search.

### Round 88 — Which unknowns does the product attribute to call results?

Run ruby diagnostic_rank.rb with the round 71 roots. Diagnostic, slot and residual tests passed. Keep the round 80 first-hit partition. Join the original full diagnostic rows on the same inventory IDs. Deduplicate 772 rows to 766 slots, keeping four returns with conflicting categories separate. No diagnostics were imputed for the fourth application.

| Product reason | Receiver | Local | Argument | No edge | Total |
| --- | ---: | ---: | ---: | ---: | ---: |
| Unknown call result at return | 92 | 7 | 35 | 39 | 173 |
| Unknown receiver at return | 37 | 2 | 5 | 26 | 70 |
| Mutable array at return | 13 | 2 | 3 | 19 | 37 |
| Untyped actual at parameter | 15 | 2 | 1 | 124 | 142 |
| Field write naming first unknown | 64 | 6 | 12 | 57 | 139 |
| Remaining reasons including mixed | 27 | 8 | 15 | 155 | 205 |

The product explicitly names a call result at 173 returns. A candidate edge reaches 134 of them but may concern a different expression. The 113 distinct result labels reach at most eleven slots each (indexing). A label is not a pair. Project diagnostics can normalize names. No grammar or proof change. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples.

Next align the named operation and source line with AST calls inside the actual definition. Rank adjacent operations around unique aligned blockers, separating ambiguous lines and normalized labels. Do not infer that fixing a reported blocker suffices for the entire slot.

### Round 89 — Does the reported result actually touch a pair?

Run ruby align_results.rb with the round 71 roots. Alignment and diagnostic tests passed. Require the diagnostic file, definition line and method name, then exact expression start line and operation name within that body. Skip nested definitions, refuse ambiguous matches and do not guess normalized names. Count a return once per adjacent pair, preserving receiver versus argument index and stopping positional numbering at splats. This measures adjacency in either direction, not whole-body sufficiency.

Of the 173 result diagnostics, 167 locate a unique call and six have multiple same-name calls on that line. Among the 134 with earlier screen edges, 113 have an adjacent call, 15 have none under this test and six are ambiguous. Among the 39 without earlier edges, four have adjacent calls and 35 do not. These four require separate flow validation. Of 130 keys, 122 reach one return, six reach two, one reaches three and one reaches seven. No matched key reaches ten. The fourth inventory lacks product diagnostics and was not added as zero. No grammar or proof change. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples.

Next review the last ten rounds. Cross-check the aligned keys against the fourth source-only upper screen, preserving the two columns and measuring whether the four newly observed adjacencies occur inside block or keyword inputs. Do not treat an adjacent operation as proof that its result matters.

### Round 90 — Ten-round review and fourth-source sensitivity

Run ruby review_rank.rb with the same private roots. All ten round 81–90 test scripts passed. Compare the 130 aligned keys from the three matched projects with distinct fourth-source returns using the round 80 receiver and positional argument paths. Only ten keys have a positive fourth column. Leading splits are 7+0 and 2+2. No key reaches ten. Of the four aligned returns previously missed, two are inside parenthesized short-circuit OR expressions and two inside blocks. None is under a keyword hash.

As a sensitivity check only, scan the entire fourth-source method body with the same immediate adjacency definition as round 89. This intentionally loose bound includes discarded expressions, as the test demonstrates. Never use it for the score. One key, tag to span, rises to 1+11 on this loose bound. Check whether these operations feed results before considering any synthesis. The fourth signature artifact query remains empty.

Review of rounds 81–90: no measured progress toward 40. Matched lower bounds A 0 to 0 and B 0 to 0. Constructor binding recovered ten previously missed matched destinations but no new qualifying pair. Diagnostic alignment shrank the result question to 117 returns with actual adjacent operations. More syntactic matches alone have not justified a type. No new grammar or theorem. Reference 56 pairs, seven additional principles and 49 examples.

Next test the one sensitivity outlier for discarded values and block semantics, then move to the 139 field diagnostics with a named first unknown. Rank pairs at the reported write rather than anywhere in the method.

### Round 91 — Where does the first unknown in a write occur?

Run ruby write_rank.rb with the round 71 roots. Write, review and alignment controls passed. In the fourth source-only inventory one of eleven tag to span calls is the direct method tail. Nine feed addition inside a block and one feeds concat inside a block. None is immediately discarded. The latter ten require a separate block and outer-return dependency argument. No product-credit claim.

For fields match the reported file, line and variable, then the first unknown expression inside that write RHS after newline normalization. An initial pass conflated arguments and statements containers with their sole child. Excluding these structural nodes reduced ambiguous cases from 19 to four. Repeated identical expressions remain ambiguous. Of 139 matched fields, 50 have a local read, 16 an instance read, four a control expression, four ambiguity, two no text match, 16 an isolated call and 47 a call with a neighbor. The 41 adjacent keys reach one slot for 32 keys, two for six, four for two and fifteen for params to []. This screen can see calls nested inside write expressions. Its fifteen cannot be added to earlier lookup counts without a slot union.

No grammar or proof changes. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. Next compare the fifteen diagnostic fields against the prior eight matched receiver fields and constructor additions, classifying intervening consumers and competing writes. A first unknown can be necessary without being sufficient.

### Round 92 — Are the fifteen lookup diagnostics new field targets?

Run ruby write_overlap.rb with the round 71 roots. Overlap, write and constructor tests passed. Match the diagnostic to the lookup or its receiver and walk the expression path back to the RHS. Compare by field identity against the receiver, local and constructor union. Keep the three matched inventories separate from the absent fourth diagnostic baseline.

Nine prior fields (eight plus one constructor copy) intersect fifteen diagnostic fields in seven, giving seventeen distinct matched fields. All eight additions feed a positional argument, three followed by further receiver operations. Of the seven overlapping fields, one takes the lookup directly, two use short-circuit OR and four have receiver operations. Six of the fifteen have multiple indexed writes. Three also have integer literals, two also have calls without a lookup, and one has a lookup in both writes. A common lookup shape does not establish equal keys or equal output types. Nine have a single indexed write, only one direct. None of these categories alone meets the ten-slot search threshold. Do not add the diagnostic and prior counts.

Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. No new grammar or theorem. Next align the 142 untyped actual diagnostics to argument expressions, recording how often the supplied file and line remove speculative same-name edges and ranking pairs by distinct formals.

### Round 93 — Does a diagnostic line disambiguate the actual argument?

Run ruby actual_rank.rb with the round 71 roots. Actual, slot and alignment tests passed. Use exact owner and method for formal lookup, then file, expression start line and operation for the call (new for initialize). Map simple positional and named keyword arguments without splats. This narrows textual candidates only. Dispatch, defaults, other callers and nested evaluation remain unverified.

Of 142 matched parameters, 107 map to one expression. For 49 of them the operation name occurs at multiple call sites across the project. One line remains ambiguous. Of 34 misses, 31 have no calls from that file in the current index and three have a call on the line but no matching method in the file. The full diagnostic path mix is 121 Ruby, 19 ERB and two Rake. No template evaluation was performed.

The 107 expressions comprise 41 calls, 55 ordinary local reads, three implicit it reads and eight field reads. Eighteen expose internal adjacent pairs after local resolution. The 27 keys reach six parameters for one key, three for one and one each for 25. No matched key reaches ten. No grammar or proof change. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples.

Next check which missing files exist in the pinned trees. Recover statically parseable call fragments without evaluating templates or changing the denominator. Compare the resulting rank with this control before expanding any rule.

### Round 94 — Can missing caller files be recovered statically?

Run ruby extra_actual.rb with the round 71 roots. Extra-actual and actual-rank tests passed. All 31 previously unindexed diagnostic references resolve to regular pinned blobs. Add only calls to the file and line index, leaving definitions and the slot universe unchanged. Ruby and Rake are parsed as text. For ERB, mask markup and comments, retain newlines and parse the combined Ruby fragments with Prism. Reject escaped delimiters or syntax failure. This approximation cannot recover template locals or guarantee Rails execution semantics. No templates or tasks ran.

Of 19 ERB references, 18 aligned and one was ambiguous. Nine of ten additional Ruby references aligned. Both Rake references parsed without a matching operation on the diagnostic line. Across all 142, alignment increased from 107 to 134, leaving two ambiguities and six missing calls. Six more expressions with adjacent pairs came from ERB, giving 24. Of 32 keys, 29 reach one slot each and the others reach two, three and seven. No individual key reaches ten in this parameter-only inventory.

Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. No grammar or proof change. Next union identical ordered operation and position keys across aligned returns, writes and actuals. Preserve distinct slot kinds and distinguish direct evidence about the first unknown from adjacency anywhere inside an untyped argument. Recheck the role of bare template identifiers before treating them as producers.

### Round 95 — Which identical keys survive a joint diagnostic ranking?

Run ruby joint_rank.rb with the round 71 roots. Joint, actual, extra-actual, result and write tests passed. Union by application and full slot ID for each ordered operation pair and receiver or positional index. Preserve diagnostic adjacency for returns and writes. For actuals distinguish a pair containing the resolved root from one deeper in the expression. Flag ERB pairs with no witness free of ambiguous bare calls. The fourth column uses the prior source-only receiver/local and positional screens. It has no diagnostic alignment.

| Pair | Matched breakdown | Matched | Fourth source only | Optimistic sum |
| --- | --- | ---: | ---: | ---: |
| params to [] | 15 writes, six actual roots, one uncertain template | 22 | 12 | 34 |
| [] into find, first argument | four writes | 4 | 16 | 20 |
| cache to fetch | seven returns, one write | 8 | 0 | 8 |

Of 195 keys, 173 have one matched slot, thirteen have two, five have three, two have four, one has eight and one has 22. Four template pair-slot incidences are uncertain across all keys. The 34 here and round 86's 34 use different screens and are not interchangeable. No new eligible key. Defer cache to fetch. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples. No grammar or theorem change.

Next measure overlap of the two leaders and their terminal consumers. Test whether a shared bound on normal request values would settle a slot even when scalarity is unavailable. Check shipped request-value and finder contracts first. Keep ambiguous template evidence out of verified counts.

### Round 96 — Can normal completion help without assuming scalar IDs?

Run ruby request_overlap.rb with the round 71 roots. Request overlap and joint tests passed. Keep the round 95 keys. All four matched find writes overlap lookup writes, leaving 22 distinct matched slots including seven actuals (one uncertain ERB). The fourth source-only screen has 28 distinct targets, no overlap under its narrower path definitions. No product conclusion follows for them.

The fifteen matched writes end at find (four), OR (two), a raw lookup (one), a direct conversion (three), or another operation (five). RequestValues already supplies a conditional union for arguments, including arrays, uploads, nil and nested parameters. It does not make an arbitrary field read scalar. The shipped finder overloads do not cover this entire domain with a concrete result. For a single primary key, scalar and list inputs can yield different shapes. Normal completion alone does not choose one.

The three conversion fields contain eight indexed writes: four integer literals and four to_i calls recognized on isolated RHS text by the shipped RequestConversions detector. Given the standard request domain and conversion dispatch, normal writes agree on Integer without scalarity. This is existing behavior at expression level, not proof of field initialization, full-file eligibility, or all writes. No new credit or specialization. Matched lower bounds A 0 to 0 and B 0 to 0. Reference 56 pairs, seven additional principles and 49 examples.

Move to the 70 receiver diagnostics from round 88. Align the named receiver expression and its immediate consumer, then union identical keys with the joint ranking. Check whether a different operation now reaches ten before search.

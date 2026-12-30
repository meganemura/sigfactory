# Candidate sets and finite evidence

This experiment is off the product path. It emits no signatures. Run from
the repository root with the same pinned source and a separate disposable
generated project. Use a fresh private destination outside the repository.
The JSON contains locations and must stay private.

```sh
d=verification/experiments/table_closure/chain
for script in trial narrow demand_trial cut; do
  ruby -W0 -Ilib "$d/$script.rb" "$root" "$project" "$private/$script.json"
done
ruby "$d/minimum.rb" "$root"
```

The scanner models lexical method results, parameters and fields. A return
means a normal result. Reads presuppose initialization and matching storage.
Visible writes and calls need separate coverage assumptions. Unknown sites
are recorded separately and cannot be assigned to arbitrary targets.
The scanner is incomplete, especially for dynamic scopes, callbacks,
nested constants, mutation, argument binding and exceptional control flow.
An inferred lexical owner is not evidence of runtime dispatch.

* Trial holds out one simple signature at a time and asks for one step.
  The collective experiment starts with the source closure and restores one
  missing signature at a time. Count only other slots that depend on that
  decision. Depth counts edges from a root. A narrower Boolean is tracked
  separately. Agreement with generated signatures does not prove validity.
  Barrier groups can overlap. Supplying available answers in a group
  measures sensitivity to that intervention. The isolated syntax switches
  instead change the equations and rerun inference. The rejected query
  inventory uses one immediate explanation per query.
* Narrow enables branches and short circuits as unions of possible values.
  Each external input permits the whole alphabet including nil and an
  outside atom. A Boolean expands to both truth values. Iteration from
  bottom and top computes extremal solutions on a finite powerset. Unequal
  bounds show ambiguity. Equal bounds need not be singletons. Even a unique
  singleton depends on coverage. Cutting a fully open equation replaces
  its inputs with a hypothetical answer. Removed bits count slot and atom
  pairs, excluding the decision. Alphabet sizes vary across projects.
* Demand tests a stronger assumption of a uniform class throughout each
  connected component. It intersects domains and then filters by ordinary
  method lookup in a frozen snapshot. Unknown ancestors and outside
  classes remain eligible. Dynamic dispatch and heterogeneous stores
  can invalidate this assumption. Discard conflicts and keep this
  experiment separate from forward derivations.
* Minimum erases types and requires every producer. Exclude instance
  initializer results but retain their parameters and writes. Every
  stopped slot must be supplied. Each cyclic component remaining after
  those decisions needs at least one more decision. Start with all cycle
  vertices and delete redundant ones, checking closure again. The result
  bounds structural coverage only. Cut restores available simple signatures
  on that proposed set and rechecks type agreement among producers. It
  counts reviews once per derived slot and local premise category.
  Decisions need their own review. Different bodies can need distinct
  checks even within one category. Missing signatures and incompatible
  inputs remain unresolved.

On the four fixed inputs the structural graph has 3,934 targets. The
3,426 forced slots break all cycles. Another 211 slots have source-only
structural support and 297 follow structurally. This does not establish a
consistent complete typing. The bounds for a complete Ruby typing remain
open.

Receiver proves a normal explicit send given a typed receiver and coverage
of every reachable lookup after argument and block evaluation. The Shop
witness starts from an existing object. Bounds proves finite paths form
the least fixed point of value flow. A loop alone admits both full and
empty solutions and has no finite evidence. The trace covers initial nil,
an intermediate write and a later value. Translation from Ruby execution
to those paths remains an explicit obligation. Neither theorem verifies
the scanner or the generated reference inventory.

## Varying receivers

Run family.rb with the same three arguments as trial.rb. For a paired run
use another private file and append arity as a fourth argument. Buckets 0,
1 and 2 represent no lexical body, one body and at least two bodies.
Only previously unresolved receiver edges are changed. The intervention
requires every normal send to land in the selected instance bodies. Arity
excludes definite mismatches for simple required-argument lists. Splats,
forwarding and keyword shapes stay conservative.

Across all four source trees, 908 of 1,057 such send sites had no
same-name instance body. Of those 908, 712 had another call as receiver.
The remaining sites had one body in 82 cases and multiple bodies in 67.
The name-only intervention yielded five extra conditional answers but
produced a disagreement in a separate signature holdout pilot. An unrelated
method shared the name and took a different number of arguments. Filtering
by arity removed that disagreement. Equal arity still cannot establish
coverage. No experimental answers are exported. Receiver.family permits
different receiver classes on different executions, provided the class
set covers every normal object receiver and lookup holds after argument
and block evaluation for each such class.

## Shared external assumptions

Run contracts.rb with the four source roots. Run agreement.rb with a
single root and its generated project. Only aggregates are printed.

Replace each absent family with an opaque input. Shape groups by message
and the sequence of argument syntax kinds within each application. Origin
additionally separates lexical receiver slots or call origins, falling
back to a distinct site when unresolved. Neither proves that the same
contract applies. Compare only direct single-send result equations with
simple reference tags. Different upper bounds need not contradict each
other. Agreement cannot certify unobserved cases.

| Grouping | Inputs | Needed for full structural gain | Extra slots | Require several inputs |
| --- | ---: | ---: | ---: | ---: |
| Shape | 429 | 386 | 750 | 53 |
| Origin | 816 | 697 | 750 | 82 |

Each target requires all its producers. Walk backwards from the extra
slots to collect necessary inputs. Replaying just these inputs reproduces
the full gain. With this rule an extra slot reached from a single input
cannot also be reached from a different single input. The difference
between collective gain and the sum of individual gains therefore counts
joint dependencies. The denominator here is 908 missing-family sites,
which may feed several targets or share a target. All numbers describe
the graph with types erased. No new type is claimed.

Joint.support proves both directions for finite all-input trees.
Joint.minimal gives a sufficient set. Joint.joint rules out any singleton
when two distinct inputs occur. Joint.unique proves that a fresh target
cannot be credited to two different singleton interventions. This model
excludes alternative derivations. The Ruby pilot independently checks
the support union against the backwards walk and counts singleton
supports against replay. Under origin grouping, 668 new structural
targets need one key, 68 need two, 12 need three and two need four.
The graph extraction and its correspondence to trees remain unverified.

## Consistency of shared tags

For each newly reached target, collect literal tags through every input.
Collapse truth values to a Boolean for this test. Connect two targets if
they share any required contract. In a model where every input to a join
must have the same tag, a component with distinct literal tags cannot be
satisfied. A single literal tag constrains a solution without certifying
the unknown inputs. A free component can accept arbitrary common tags.
This is a deliberately restrictive model. Ruby unions and subtyping can
admit other solutions.

| Grouping | Free targets | One forced tag | Inconsistent targets |
| --- | ---: | ---: | ---: |
| Shape | 536 | 199 | 15 |
| Origin | 657 | 92 | 1 |

One target had incompatible literals on its own. Another 14 belonged to
one inconsistent component only under shape sharing. Consequently a
structurally sufficient cut need not admit a simultaneous single-tag
assignment. The Shop regression shows how two locally possible joins
can force incompatible tags on one shared input.

## Union widths and intervention budgets

Run unions.rb with all four source roots. Each result is the union of
its fixed tags and the sets supplied for its distinct external keys.
Boolean literal tags are combined as before. With nonempty inputs of
size at most c, fixed width f and k required keys, the individual minimum
is max(1, f) and the maximum is f + ck. The latter assumes enough fresh
tags and is attained simultaneously by disjoint inputs. Individual minima
need not be simultaneous. No cardinality cap is asserted for Ruby.

For c = 1 the worst widths 1 through 5 occur at 596, 134, 14, 5 and 1
targets respectively. A width of one does not identify which tag occurs.
An entirely open required key can add any tag, even under a positive
width cap. Union.possible exhibits a singleton replacement. Union.stable
shows the result is fixed once all needed inputs are supplied. For
independently bounded inputs, Union.sufficientAndNecessary characterizes
valid upper bounds without choosing exact assignments. The theorems are
about union formulas, conditional on complete extraction.

Connected components in the origin model have at most four required keys.
Enumerate all subsets per component, then maximize the sum of scores over
all budget splits between disjoint components and applications. Each
covered target counts once. The optimization is exact for these formulas
with unit cost per supplied key. Review costs and the feasibility of
supplying real contracts are separate questions.

| External keys supplied | Maximum additional targets with all inputs supplied |
| ---: | ---: |
| 1 | 5 |
| 10 | 36 |
| 40 | 104 |
| 70 | 164 |
| 100 | 215 |
| 260 | 375 |
| 697 | 750 |

The 750 targets are the structural gain of the external intervention,
not the entire application population. A supplied key is never counted
as a target. The Shop test checks the budget curve against exhaustive
enumeration with fresh disjoint tags.

## Lossless sharing

Run sharing.rb on the same roots. Replace the inputs of each group by
their union. Count a target as affected when it receives a new input,
even if a particular assignment happens to give that input a redundant
tag. Added pairs count previously absent target and input pairs.
Only inputs used by the 750 selected targets take part in these unions.

| Group key | Groups | Affected targets | Added pairs |
| --- | ---: | ---: | ---: |
| Message and argument syntax | 386 | 463 | 1,932 |
| Also receiver kind, with unresolved sites separate | 613 | 139 | 428 |
| Also the set of calls on the receiver origin | 625 | 119 | 345 |
| Separate origins | 697 | 0 | 0 |
| Message shape and identical consumers | 667 | 0 | 0 |
| Identical consumers alone | 631 | 0 | 0 |

Sharing.exactPartition proves that grouped unions preserve all answers
for every set assignment exactly when keys in a group have the same
consumers. Assume each target has a tag outside its fixed literals.
The necessity witness assigns that tag to a missing member and allows
empty sets elsewhere. The coarsest exact partition therefore has 631
groups across the four applications. Adding targets requires recomputing
the partition. Grouping can reduce the number of summaries to propagate,
but all 697 original obligations still need evidence.

## Sharing implementation checks

Run owners.rb with a source root and its disposable generated project.
The pilot uses only the frozen lookup cache. For each message, collect
the first instance entry on each recorded class chain. Each incidence
between an input and an owner plus message requires a check on either
endpoint. A missing family or incomplete chain forces a direct check.
A maximum matching supplies a lower bound on the remaining cost. The
alternating search builds a cover and verifies equality to that bound.
The Shop tests include exhaustive comparison on all 512 three by three
incidence graphs. Cover.lower proves the injection for matched pairs.
Cover.sound makes the dispatch and result obligations explicit.

On the earlier lookup snapshots, 14 of 697 inputs lacked a family, 72
had one recorded owner, 102 had two to four and 509 had five or more.
The four minimum unit costs were 158, 197, 84 and 204. This gives 623
direct checks plus 20 shared checks, with 54 fewer endpoints overall.
Requiring a uniform receiver satisfying all the other observed syntactic
message demands on its slot narrowed 48 families but reduced total cost
only from 643 to 638. This assumption can fail on alternative branches.

One shared check must handle every associated receiver, argument and
state, possibly with distinct postconditions. It can be more expensive
than a direct check. Frozen instance lookup omits dynamic dispatch,
singleton behavior, classes outside the snapshot and changes to tables.
Coverage for all nondirect calls is a separate obligation. A missing
method on one class does not rule out successful dynamic dispatch.
No results from the cost model are counted as verified types.

## A framework family with two normal exits

Run permit.rb with a source root, its disposable generated project and
the corresponding installed strong_parameters.rb. The audit checks a
pinned source digest and compares first lookup locations for the named
framework class against the supplied source. It checks a file suffix,
method name and definition line. It does not establish identity of the
loaded file or of the actual receiver at any application call.

In the four earlier snapshots, the named lookup checks passed for both
revisions. The filter helper in one revision returns a local after a
setter. In the other it returns the result of permit!, whose inspected
body ends in self. The latter needs an additional dispatch and identity
premise. The normal-result model tracks allocation, arbitrary intermediate
state changes preserving the local, and both exits. Translation and
coverage remain explicit assumptions. The Shop witness permits an inner
flag while only the parameter receiver returns normally from the send.

Of 32 external inputs named permit, 27 follow a syntactic require on
params, four use params directly and one has another shape. Together
they structurally support 33 targets with no additional fixed tags.
An inner require can return false. Assuming that every inner result is
a parameter object would be unsound. The outer theorem instead requires
coverage of every successful send, including alternative implementations.
No receiver or return type is certified by these counts.

Permit.split separates successful implementations from receivers with
no normal result. On each earlier snapshot, a sample of nine named classes
gave one framework entry and eight absent methods with the basic fallback.
The sample includes both Boolean classes, nil,
strings, integers, floats, arrays, hashes and the parameter class. This
sample is not a bound on actual inputs. Across all four class inventories,
24,390 rows had the basic fallback, 7,087 remained unknown, four reached
the named entry and one reached another implementation. The fallback test
checks only the recorded owner and native marker. It cannot establish that
a missing send always raises, or exclude later changes and singleton
methods. The no-normal-result branch still needs an explicit proof.

## Parameter cache and single-key reads

Run params.rb with the source and generated project. Of the 32 inputs,
27 used a single string or symbol literal key, four used the reader
directly and one had a different origin. For the first 31, the lexical
class's first recorded reader and writer were both in the expected
framework module on the earlier snapshots. This checks owner names only.
No explicit setter calls, cache stores, reader or writer definitions or
literal reflection markers were found by this scan of application Ruby.
It cannot see generated code, all reflection, framework writes or
receiver changes inside blocks.

Params.safeWrite characterizes the abstract cache invariant after a
writer call. Hashes are wrapped. Nil and false trigger fresh allocation
on the next read. Passing an unrelated truthy value through the setter
breaks the invariant. Params.chain handles conversion and a normal
outer send under a closed lookup domain and the absence of normal sends
for all non-parameter alternatives. The scalar and array categories
require independent evidence for that absence. The source observations
do not establish these premises or certify an application type.

## Priority at one request key

Run request.rb with a source root and the corresponding installed
action_dispatch/http/parameters.rb. The two pinned revisions return
a cached parameter map if available. Otherwise the path map overrides
the query map, which overrides the body. The EOF fallback omits the
body. A present nil differs from a missing key. Priority.exactCheck
gives necessary and sufficient obligations for the independent
per-key alternatives. Priority.requestCheck proves that the fallback
adds no further value obligations in this model. A cached map is a
separate alternative. Missing keys there do not restart the merge.

Grouping literal string and symbol spellings within each application
gives 19 keys across 27 reads. Thirteen occur once, four twice and two
three times. This grouping does not show that different requests
supply the same values. Without guaranteed presence or exclusions,
each key needs up to four source checks, or 76 per-key checks if each
covers every relevant request. The selected header, writer and direct
mutation markers were absent from the scanned application Ruby.
Middleware, request caches, aliases, parser configuration, key
normalization, controller callbacks and subsequent mutation remain
outside the proof.

## Sharing a value bound across keys

Run reads.rb with a source root and generated project. Map.allKeys
proves a common value bound for arbitrary overlays and transformations
that either preserve an old value or introduce a checked one. Map.read
includes both missing keys and conversion of present values. This
requires a bound for every source table and subsequent mutation.
It permits key changes without assuming every lookup returns the same
value. The proof is abstract and does not validate request parsers.

On the earlier snapshots 469 implicit zero-argument params reads occurred
in application Ruby. Of these, 440 were in unique instance definitions
outside nested scopes and blocks with a matching lexical reader owner.
356 had a simple literal index. Immediate syntax for those 356 included
123 arguments, 121 receiver uses, 71 association pairs, 26 guards or
choices, six statement positions, three local assignments, two field
assignments and four other contexts. Of the arguments, 19 matched a
lexical required positional shape, 49 lacked a local body, 52 lacked
a resolved destination and three were complex. Receiver uses included
38 conversions, 26 predicates, 24 further lookups and 33 other sends.

Separately, 69 of the 697 external inputs were entirely made up of
syntactic chains rooted at params. These structurally support 75 of
750 targets. The chains may include later sends whose results do not
share the input bound. Counts of matched lexical sites and structural
inputs have different populations. Neither establishes dispatch coverage.

Run pass.rb with the same arguments as reads.rb. It
replaces only the eligible argument edges with one symbolic bound.
All competing incoming edges remain mandatory. The 19 occurrences
reach 14 distinct parameter slots. Supplying the bound unlocks eight
of those slots and two further parameters, all in one application.
No method result or field becomes structurally available. The six
blocked slots have six unresolved source edges and one local binding
stop. These are dependency counts, with types erased. An external
bound on a collection of values does not imply a single concrete tag.

## Conditional conversion and predicate results

Run results.rb with a source root and disposable generated project.
Assume a normal-result contract for each selected message, only on
explicit sends with no arguments, block or safe navigation and an
unresolved receiver edge. Compare four conversions and four predicates
individually by family and together. No method name guarantees a
contract. These assumptions cover overrides and dynamic dispatch and
are not verified by this experiment.

On earlier inventories, 64 immediate receiver uses after a lexical
request index included 38 scalar conversions and 26 predicates. Only
seven occurred on eligible edges. The others had a surrounding call
(14), if (13), argument list (9), short circuit (9), association (7),
when (2), local assignment (2) or safe navigation (1). Matching uses
the message token so an inner conversion cannot justify an outer call.

In that subset, conversions gave five conditional results and predicates
gave zero. Two results agreed with simple reference tags and three lacked
a comparison. Across all receiver stops, conversions gave 28 and
predicates 24. Together they changed 76 edges on 70 targets and yielded
52 conditional answers (39 returns, 12 fields, one parameter). Only one
answer was downstream of the directly modified targets. Thirteen answers
agreed with simple reference tags, 39 lacked a comparison. No observed
agreement establishes semantic correctness. The intervention supplies
no oracle decisions and yields no unconditional types.

## A ceiling imposed by connectivity

Run reach.rb and context.rb with the four source roots. Erase types and
remove the structurally available base before measuring downstream
paths. Reach.upper proves that every fresh result in a fixed all-input
system has a route from a seed entirely outside that base. This bound
does not cover new rules, changing a base result or selecting new edges
from receiver types. A route alone does not discharge other inputs.

With branches and short circuits enabled, 211 of 3,934 slots are in the
structural base. Of 3,723 remaining slots, 3,040 are isolated and 3,363
have no outgoing edge in the residual graph. At most 381 can be reached
from another residual slot. For a budget of one tenth of each original
application graph rounded down (78, 124, 54, 136), the following bounds
are for additional path endpoints only. A greedy union gives the lower
witness. For any prefix, the sum of the largest budget-many remaining
marginals plus the prefix size bounds the optimum union from above.
Include each seed in its own set and subtract the budget at the end.

| Edges | Path witness | Path upper bound |
| --- | ---: | ---: |
| Current equations | 381 | 381 |
| Also lexical mentions in final expressions | 1,119 | 1,311 |
| Also lexical mentions throughout bodies | 1,299 | 1,516 |
| Also unresolved calls linked by name | 1,842 | 1,850 |

The last three rows are sensitivity experiments only. Mentions include
discarded arguments, shadowed names, guards and nested scopes. Same-name
calls can link unrelated classes. These edges never enter inference.
Even the first row is optimistic because it ignores other producers.
The greedy witness is not a lower bound on the number of types gained.

## Which remaining mentions could carry a value?

Run tails.rb on the source roots. Among the 930 residual targets newly
reachable by final-expression mentions, classify the first boundary
encountered walking from the result into each mention. Count a target
once, using mixed if several categories occur.

| Boundary | Targets |
| --- | ---: |
| Receiver | 227 |
| Mixed | 194 |
| Argument | 173 |
| Unsupported syntax | 103 |
| Block | 94 |
| Guard | 85 |
| Assignment arguments including indices | 14 |
| Local method result | 13 |
| Construction | 11 |
| Discarded statement | 10 |
| Value | 6 |

These are lexical possibilities. In particular, a guard can affect
which value is returned without contributing its own value. Shadowing
and nonlocal returns still need separate checks.

Run assignment.rb on a source root and generated project. In a separate
experiment on the full graph, take the last argument of an ordinary
setter or indexed assignment as the normal expression result. Exclude
safe navigation, blocks, splats and keyword shapes. Assignment.normal
proves the rule for a three-phase abstract evaluation. The Shop witness
has a writer returning false and an assignment evaluating to true.
The mapping from Ruby to this evaluation remains a premise.

In the earlier pilot 35 setter and 12 indexed edges gave six conditional
answers. Four agreed exactly with simple reference tags and two literal
truth values were narrower than a Boolean reference. None propagated
further. All counts exclude decisions and no signatures were written.

## Preserving a receiver

Run preserve.rb with one source root and its reference project.
Hypothesize that a selected implementation returns its receiver on
ordinary completion. Restrict tap and each to literal blocks with no
syntactic break, and freeze and itself to calls without blocks.
Exclude safe navigation and argument lists. The check cannot rule out
all nonlocal control flow or overrides. In particular, arbitrary each
implementations need not return self. Preserve.exact separates ordinary
and escaping results in this abstract model and gives a counterexample
to ignoring the latter.

The initial scan saw 17 candidate tap edges, 26 each edges and two
freeze edges, with one more tap rejected for its block shape. The
combined replay exposed one additional nested freeze. The structural
forced count fell from 3,426 to 3,420 and downstream reach increased
from 381 to 387. The each intervention alone achieved those changes.
All six newly unblocked targets could be reached individually from a
single producer with types erased. No new typed target was obtained
from source closure or by restoring eligible simple reference inputs
one at a time on those dependencies in the earlier pilot.

## What does the consumer need from an array?

Run arrays.rb and map_join.rb with a source root and generated project.
On the earlier inventories, nine unresolved slots had an exact simple
array element reference. Eight single restorations had no effect. One
recovered another reference slot by ordinary forwarding. Restoring all
nine together yielded zero additional targets. Of 92 syntactic chains
only four started at a modeled receiver slot. Other starts were nested
calls (32), calls with blocks (25), external calls (11), literal arrays
(4), locals (2) and other syntax (14). The names do not establish array
dispatch. A normal indexed read, first or last on a modeled array retains
the missing alternative. The Lean list model proves optional lookup and
mapped lookup for natural indices, including empty and past-end cases.
It does not model mutation or Ruby dispatch.

A separate experiment asks only for the intermediate shape needed by
join. Seventeen map-to-join sites met the syntax filter. Assuming map
produces an array on normal completion, the block cannot replace the
result and join returns a string, 14 additional conditional slots closed.
Five matched reference tags and nine were unchecked. No gain propagated
beyond the direct sites. Neither intermediate arrays nor their elements
are counted as new types. Arrays.consume proves composition given both
contracts and the intermediate state. Neither contract follows from the
message name. Forwarded blocks other than symbols, syntactic breaks and
safe navigation are excluded.

### Sharing a consumer across producers

Run consumers.rb with the same two arguments. Replay all 64 subsets of
six switches per application. Each replay reconstructs the graph and
checks the resulting answers against the full run's support. The join
switch and at least one producer switch must both be active. These are
rule counts, not counts of verified premises. Dispatch, translation and
block behavior can require separate review at each occurrence.

Across the earlier snapshots the producer contributions were map 14,
compact_blank 4, pluck 3, scan 3 and array literals 1. The best totals
using one common subset across applications for budgets zero through
six were 0, 0, 14, 18, 21, 24 and 25. Sixteen conditional answers had
matching reference tags and nine were unchecked. None triggered another
slot. Five join occurrences lacked a supported producer shape. In
particular, compact_blank can also apply to non-arrays. Its producer
assumption must be checked, even when the name and syntax match.

## Carrying the model through a relation

Run relation.rb with a source root and generated project. Append union
to combine distinct model tags and explicit nil writes. A qualifying
where call needs arguments and a constant receiver. An argument-free
where can return a chain object. A first call with a limit can return
a collection. Exclude both. Check the class lookup owner for where and
the model-specific relation class's instance lookup owners for where
and first. These frozen owner checks do not establish constant identity,
method body identity, the actual relation subclass or dispatch stability.

Across the earlier inventories all 12 where-to-first occurrences came
from one application. Nine had matching constant and lookup shapes and
three had indirect receivers. The nine candidates targeted seven slots.
Exact agreement among producers gave four conditional answers. Joining
a separate nil write and combining two model alternatives gave six.
All six matched reference tags up to union ordering. No further slot
followed. The remaining slot also had unrelated unresolved stores.

Relation.first proves the optional result for lists whose records
satisfy a model bound. Materializing fresh rows requires that bound.
Filtering can preserve it by membership. Relation.joined combines two
optional results without losing the empty case. These statements do
not prove the ORM implementation or infer that a matching row exists.

## Isolated slots can still have users

Run isolated.rb with all source roots. Count non-base slots with no
incident edge to another remaining producer or consumer. Exclude self
loops from the isolated population. The 3,040 isolated slots comprise
1,775 method results, 905 parameters and 360 fields. For the results,
623 had a lexical call candidate, 548 had only matching call names,
323 had only a matching symbol and 281 had none of these markers.
This ordering assigns the strongest available marker. Lexical matching
does not establish dispatch. Among the 176 lexical call occurrences
immediately inside argument lists, 100 had a destination outside the
definition table, 74 had no resolved destination and two had unsupported
parameter forms.

Of the isolated parameters, 796 had a same-name local read at depth
zero, 86 had only nested reads and 23 had no matching local read.
These counts include shadowing and reassignment. They motivate a
binding-sensitive analysis and cannot be used as flow equations.

## Requirements of isolated parameters

Run requirements.rb with the four roots. Run profile_check.rb with
alternating source roots and generated project directories. A profile
contains distinct message and positional argument count pairs. The
pilot skips nested scopes, explicit rebinding and a few reflective
operations. This is a syntactic filter. It does not prove binding
stability, reachability, visibility or argument type compatibility.
Safe calls, blocks, keyword arguments and splats do not add requirements.

Of 796 depth-zero matches, 20 had assignment markers, 446 had no
simple receiver use and 330 had a profile. Among these, 218 had only
simple sends in the selected scope and 112 had other uses too. Pooling
the applications gave 193 profiles and 215 distinct message shapes
for 506 parameter and message pairs. A repeated profile accounted for
174 parameters. The earlier reference inventory separately contained
174 interfaces, 50 typed slots, 104 untyped and two absent. These two
counts of 174 need not refer to the same slots. Only 26 tags qualified
for the simple label comparison. Only one repeated labelled profile
allowed a comparison, with three agreements. Requirements.counterexample
shows why accepting the same messages cannot identify a result tag.

For 79 of the 104 untyped slots the earlier diagnostic cited an
untyped incoming value. Its source scope was application Ruby in 72
cases, tests in six and elsewhere in one. Of 34 with only zero-argument
simple sends, 22 had this application source marker. These diagnostic
categories are version-specific. No observed argument value is used.

## Locating an incoming expression

Run incoming.rb with the source and generated project directories.
Use the diagnostic only to select a candidate within the scanned Ruby
file list. Match method name and enclosing line range. Require one
candidate and a leading required positional or explicit keyword match.
Do not treat the location as proof of dispatch or of all possible calls.

Of the 72 application markers on earlier snapshots, 11 came from views
outside the Ruby scan. Among 61 Ruby markers, three had unsupported
argument shapes and one lacked a matching call. The remaining 57
expressions comprised 11 explicit and seven implicit sends, four field
reads, two implicit block reads and 33 named local reads. Of the named
locals, ten had a method parameter candidate, six a block parameter,
11 a single syntactically preceding assignment and six another write
shape. Lexical order does not imply a dominating assignment. No
caller values or site lists are exported.

## From a write to a local read

Use dominance.rb and locals.rb with one source root and generated
project. Require one direct write in an earlier sibling statement
of a list containing the read, excluding captured reads and selected
reflection markers. This condition is sufficient only with correct
binding resolution, normal sequencing and no hidden mutation. Locals.forward
proves the transfer for every read covered by a finite trace from a
valid initial value whose steps preserve the binding. Locals.skipped
gives an example where lexical precedence alone fails.

Among the earlier 33 named local arguments, nine were method parameters,
five block parameters and seven passed the preceding statement check.
Five were captured, one lacked a dominating statement and six had other
write shapes. Of the seven accepted writes, five had calls on the right,
one had an array and one had a conditional.

Extending this substitution to the source equations changed 96 uses
at 94 targets. The structural forced count fell by 15 but no extra
conditional answer followed. None of the 808 individual simple reference
restorations produced an additional answer over the original replay.
The largest overlapping barriers were receiver 37, missing input 29
and external call 26. No stability proof for the Ruby scanner is implied.

### Joint rules and a shared budget

Run `ruby "$d/chain/combination.rb" ROOT PROJECT` and
`ruby "$d/chain/interaction.rb" ROOT PROJECT` separately for each input.
Run `ruby "$d/chain/budget.rb" ROOT...` once for the entire panel.
The budget counts rule families, not decisions or proof costs. It picks
one subset for the whole panel, with the first optimum retained on ties.
The structural computation erases types and excludes initializer results.
Review pairs count distinct premise names per derived slot. They do not
identify distinct proof sites or include hypothetical structural answers.

With branches and short circuits fixed, the 64 subsets of six families
preserved the original 200 answers. Of 87 additional conditional answers,
28 needed only conversion, 25 join, 24 predicates and 6 assignment.
Three needed both assignment and conversion but shared one producer
and had void references. One needed local substitution and join and
had an untyped reference. All four joint answers had depth one.
The older reference classified all 87 as 55 typed, 29 untyped and 3 void.
Only 35 simple references were comparable, with 33 equal and two narrower
Boolean candidates. The other 52 have no correctness check here.

For the 773 common single-slot restorations, induced answer counts
summed to 44 before and 45 after (median zero, maximum six in both).
The one additional effect was also available with a single family.
No joint effect was found in this matched sample. Counts across trials
are not a simultaneous solution.

`chain/Transfer.lean` composes the producer and consumer contracts with
a preserved binding and complete invocation coverage. A second caller
can invalidate the conclusion. Neither the scanner nor the mere presence
of method names proves these contracts. No product types are written.

With all six families, the exact structural minimum drops from 3,426
to 3,312 of 3,934. Structural closure covers 302 before decisions and
320 more after them. For a typed replay use `cut.rb --combined ROOT
PROJECT PRIVATE_OUTPUT`. Only 743 simple reference decisions were
available on the new cut. The replay yielded 287 conditional answers
without decisions, zero unconditional, 39 more using decisions and
2,865 still open. This counts 1,054 local premise pairs in addition
to the decisions. On comparable derived answers 216 matched and
27 were narrower Boolean candidates. These checks do not validate
uncompared answers or discharge the premises.

### Receiver roots after the combined replay

`ruby "$d/chain/receivers.rb" ROOT PROJECT` counts outstanding receiver
edges, including multiple occurrences at the same target. Of 787 uses
at 677 targets, only 12 directly identified groups had distinct message
names. Fields and method results denote possible shared contracts, not
necessarily the same runtime object. Local assignment groups use the
write location within one definition.

Of 497 unresolved call expressions serving as receivers, walking inward
found 205 implicit calls, 147 qualified calls, 111 slots, 15 assignments
and 19 other expressions. Among implicit roots 25 of 144 families reached
multiple targets. For qualified roots 20 of 110 did. The maximum fanout
was five and six respectively. Omitting the enclosing owner inflated the
qualified maximum to 15. These are lexical review groups only. Constant
lookup, block self, arguments, overrides and different invocations can
all invalidate a proposed shared result. No answer is added by grouping.

### Cost of sharing implicit roots

The receiver report also runs a structural counterfactual on the same
residual sites. Charge one decision per selected lexical family and
grant every downstream continuation for free. An old forced target is
released only when every stopped edge is covered. Existing dependencies
remain. This does not assert that any common type exists.

Of 205 implicit uses, 190 lacked arguments and blocks. Buying all 130
families released 130 targets. Buying all 24 multi-target families
released 52. Restricting those to different first message names selected
12 and released 22. The optimum buys 21 families covering 61 uses and
releases 51 targets, saving 30 decisions (11, 7, 8, 4 across the panel).
The structural minimum under these grants is 3,282. The extra 21 root
decisions are included. There are no new typed answers.

Dropping a single-target family cannot hurt net savings. For the rest,
enumerate subsets separately per application (at most eight families
each here). The release count less charges bounds savings from above
because the original forced set already breaks all cycles. Recomputing
the cut on the selected projection attains that bound. Enumeration is
exponential in the number of shared families.

Family.intersect needs a common tag and a witness at every site to
collect necessary conditions. Family.transfer uses the common tag and
a separately verified continuation contract at each site. Family.varying
shows why separate witnesses are insufficient. Family.dropSingle checks
the cost inequality used in pruning.

### Limits of enabling existing rules

Run `ruby "$d/chain/barriers.rb" ROOT...` on the combined graph without
reference decisions. Granting a barrier supplies every stopped edge of
that kind for free, including the entire send result for a receiver.
This is stronger than learning its receiver class. Inputs stay fixed.
For each acyclic target, union its own barrier kinds with the recursively
required kinds of every input. A subset sum counts all supports included
in each of the 16,384 grants. Cycles and their dependents are outside
this no-decision closure.

Of 3,934 targets, 302 require no grants, 3,422 require one kind and 207
require multiple kinds. Three stay open even with every grant. The
largest exact pair is receiver plus external call (43). Receiver alone
raises structural closure to 1,155 and leaves 2,518 decisions and 261
followers. Adding external calls raises closure to 1,848. Adding parameter
shape gives 2,254. These counts are structural, with no typed claims.

Even allowing different grants at every row, only 427 rows have any
input and only 407 have an input outside the original closure. One has
a self-loop. Thus at most 406 can follow decisions. The bound is attained
by granting blocked rows with a fresh input, deciding the self-loop and
the other unresolved rows with no fresh input. This uses 3,226 decisions,
far above a ten percent budget. The four follower counts are 97, 128,
47 and 134. Getting 1,574 followers would require changing dependencies
or the model. Grants.candidate extends Reach.incoming across all such
grants. Grants.cycleSeed shows why the loop cannot count as a follower.
The Ruby replay checks the numeric witness separately.

### Hidden inputs and the decision budget

Run `ruby "$d/chain/hidden.rb" ROOT...` and repeat with `--extended`
before the roots. The original equations and answers are unchanged.
Only blocked rows with no recorded input receive extra candidate edges.
Search stopped expressions for reads, calls and preceding local writes.
The extension also scans whole bodies rejected for control flow and
allows unreassigned local names matching existing parameter slots even
for irregular parameter lists. This can include guards, discarded values
and unrelated scopes. A mention does not prove a type dependency.

Of 3,507 rows without inputs, 3,222 are blocked. The basic scan finds
777 with a distinct non-base slot. The extension finds 1,172. Of those,
102 have a stopped edge without a candidate, 252 have candidates on
every stopped edge and at least one direct receiver or argument, and
818 have candidates on every stopped edge but no such direct use.
The remaining blocked rows include 792 outside the expression scan.

For an optimistic bound, keep the original structural base, discard
self references among new mentions and allow any one fresh predecessor
to suffice. With the extension there are 1,579 possible follower rows
including 407 original candidates. Two closed cyclic components reduce
the unrestricted bound to 1,577. Separately, greedily pack disjoint
sets of all reachable ancestors excluding the target itself. The four
packings have sizes 152, 211, 106 and 205. Each follower in this packing
requires a distinct decision by Ancestors.packing. With 393 decisions
at least 281 of the 674 packed targets cannot follow, leaving at most
1,298 followers. The cycle deduction is not applied again. This bound
only covers graphs preserving the original base whose fresh dependencies
are included in this scan. No type or feasible solution is inferred.

### Optional and keyword bindings

Run `ruby "$d/chain/binding.rb" --reference PROJECT ROOT` once per
input. Match simple leading and optional positional parameters and
explicit symbol keywords. Keep omission separate from an explicit nil.
Reject an entire formal if any visible call has an unsupported shape.
Calls outside lexical resolution remain an explicit coverage obligation.
Binding.exactInputs characterizes normal values under this model and
Binding.forward transfers the predicate under complete coverage.
Neither theorem establishes Ruby lookup or argument matching.

Of 406 previously blocked parameters, 213 had no visible call and 30
had an unsupported case. Among the other 163, 128 used actuals only,
14 defaults only and 21 both. The relaxed occurrence scan added 88
potential followers. Its 1,667 candidates include a disjoint packing of
674, hence at most 1,386 followers under 393 decisions. This scan gives
no type evidence.

The separate replay admits only direct slots and simple literals with
all inputs in agreement. Structural decisions fell from 3,312 to 3,247
with 325 initial rows and 362 followers. Conditional answers grew by
20 to 307. Of the new answers, 13 matched simple references, three had
other typed references and four were untyped. On the older reference
cut, 727 decisions yielded 46 additional answers, leaving 2,854 open
and 1,218 local premise pairs to review. Of all 353 derived answers,
232 matched, 27 were narrower Boolean candidates and 94 were unchecked.
The decision sets differ between replays. The change in counts does
not measure the effect of holding individual decisions fixed.

The paired report holds the decisions fixed. On the 727 common cut
decisions the induced count still rises from 39 to 46 without loss.
Across 760 separate single restorations it rises from 45 to 50 in
aggregate (median zero, maximum six). Two of the seven simultaneous
gains do not appear in any single gain. Each has a sufficient pair of
decisions and fails when either member is removed. One already had a
typed reference and the other an interface. This is joint propagation
within the model, with no new product claim.

### Unresolved callers

Run `REFERENCE=PROJECT ruby "$d/chain/unseen.rb" ROOT` separately per
input. Of 213 irregular parameters without lexical calls, 99 have no
matching name in the scanned method bodies, 18 have no supported shape,
29 have only other lexical destinations, 11 remain ambiguous and 56
have unique supported candidates at each compatible unresolved send.
Of these 56, 13 receive defaults only. Only eight have matching receiver
names across the proposed sends using the older reference labels.
Among 292 ordinary unseen parameters, 82 have unique supported candidates
and 14 have matching receiver names by that check. No receiver matches
were established solely by the conditional table. Lookup.resolved needs
coverage and preservation by the shape filter. Lookup.missing exhibits
an unindexed compatible destination.

Extend the relaxed ancestor calculation with direct receiver slots and
mentions in supplied arguments. This uses no reference labels. Restricting
to unique supported candidates gives 1,763 candidates and 632 disjoint
ancestor sets. Allowing ambiguous matches gives 1,798 and 617. In both
cases one candidate has only itself as input. It cannot follow and is
excluded from the packing because its strict ancestor set is empty.
Thus the respective bounds at 393 decisions are 1,523 and 1,573.
No other cycle deduction is combined with the packing. These upper
bounds do not certify attainability, dispatch, or a typed solution.

### Selecting decisions on the relaxed panel

Run `ruby "$d/chain/selection.rb" ROOT...` in panel order. The 302
original structural answers are outside the search. Count only newly
reachable non-seeds. Both models still grant all unrepresented work
for free. Neither estimates the number of sound Ruby signatures.

| Candidate calls | Any input, optimum at 393 | Minimum for 1,574 with any input | Every input, same seeds | Every input, reselected | Every input, upper |
| --- | ---: | ---: | ---: | ---: | ---: |
| Unique supported | 1,523 | 444 | 1,104 | 1,293 | 1,378 |
| Including ambiguous | 1,573 | 394 | 1,132 | 1,317 | 1,418 |

The greedy search replays each witness from scratch. For any-input
closure, each reached slot belongs to a single seed's reach. Charge
selected high-overlap targets once. In the remaining sets charge a
threshold per seed plus all positive excesses over the threshold.
Subtract the seed count. At threshold two this gives a constant plus
the budget, proving the two minimum budgets when combined with replay.

For every-input closure, a target requiring a leaf can follow only
if that leaf is a seed. Match targets to distinct required leaves,
or to bounded copies of each leaf. Each decision covers at most the
copy count among matched targets. The other candidates are counted
in full. The search also tests fractional charges split over required
leaves. These bounds leave gaps of 85 and 101. Selection.single,
Selection.relax and Selection.leaf prove the reachability facts.
The numerical certificates are checked separately by Ruby.

### Loss when every input is required

Run `ruby "$d/chain/loss.rb" ROOT...` with the same panel order.
Hold the 393 any-input decisions fixed. Of 419 lost followers in the
unique-candidate panel, 261 directly require an unreached input, 149
depend on those rows and nine remain in cycles or depend on cycles.
The wider panel loses 441 (278, 154 and nine). The largest direct group
is control flow (78 and 79). The per-kind triples count direct rows,
recoveries after granting their missing external inputs, and recoveries
outside those rows. Effects overlap.

For control-flow bodies, separate result expressions and explicit exits
from conditions and earlier statements. Retain opaque constructs. The
classification is syntactic. Shared mentions favor results and opaque
uses. Dropping both condition and discarded-only inputs leaves 56 rows
without inputs. Granting them for free yields 60 additional initial
rows in each panel. Following counts move from 1,104 to 1,098 and
1,132 to 1,124. Net coverage grows by 54 and 52 respectively. These
grants do not establish type correctness. Guard.result requires early
exit coverage and preservation of a postcondition before checking both
branches. Guard.mutation shows why an unused value can still matter.

### Early exits and rescue paths

Run `ruby "$d/chain/opaque.rb" ROOT...` in panel order and
`ruby "$d/chain/exits.rb" ROOT PROJECT` for each input. In the 26
opaque-only losses of the unique panel, 20 had rescue paths, one had
ensure and five had hidden returns. One of the 20 gained a conditional
answer. The wider panel omitted the ensure case.

The typed experiment starts with the binding replay. Collect explicit
returns even before the final statement, include nil fallthrough, and
use the else result on normal completion when a rescue body has else.
Keep every handler result. Abort the rewrite when any explicit return
is unaccounted for. Frames, nonlocal control, lookup and completeness
of exits are assumptions. Exits.covered checks the abstract routing
of success, early return and rescue. Exits.bypass shows why checking
the success continuation alone is insufficient.

Of 292 stopped non-initializer results, 83 had supported rescue paths,
186 had other supported exits, 17 had hidden returns and six had ensure.
This denominator counts directly stopped rows. The earlier 325 figure
included descendants unlocked by a free control-flow grant. Twelve new
conditional answers had eleven simple matches and one narrower Boolean
candidate against the older references. The structural minimum fell
to 3,205 with 342 initial rows and 387 followers. At 713 common simple
decisions the induced count rose from 46 to 47. In the new replay,
319 answers relied on premises alone and 2,855 rows remained open.
Review cost was 1,285 local premise pairs plus the decisions.

### Retaining old decisions and forwarding recursive results

Run `ruby "$d/chain/retain.rb" ROOT PROJECT` and
`ruby "$d/chain/recursive.rb" ROOT PROJECT`. Freeze the previous decisions
still structurally forced. Accept all answers now derived from them
without overrides. Enumerate subsets of the remaining old decisions in
increasing size, requiring every previous answer to be equal or a Boolean
refinement. This minimum is restricted to this policy and these labels.
A retained decision is still a premise even when every visible partial
input agrees. A circular justification is reported separately.

Of the 727 prior decisions, 714 suffice after exit analysis. Two decisions
beyond the forced set are necessary, one for a missing input and one
for recursion. For direct recursive forwarding require the same body,
a strict subexecution and a finite normal return. Preserve the terminal
edges and all premises. Recursive.normal proves this induction without
assuming termination of all calls. A pure cycle supplies no candidate.
The proof does not verify the translation from Ruby.

Two rows met the syntactic filter. With these premises 713 decisions
suffice, including the missing-input decision. Its three visible inputs
agree. Of 1,080 previous answers, 1,079 have identical labels and one
is a Boolean refinement. There is one extra decision-dependent result
with an untyped reference. Totals are 320 premise-only, zero unconditional,
48 following, 2,853 open and 1,305 local premise pairs. This is still a
conditional replay, not a product recommendation.

### Non-returning exit candidates

Run `ruby "$d/chain/abrupt.rb" ROOT PROJECT`. Among the 124 results
blocked on an external call after enumerating exits, 12 contain 17
candidate exception sends. Eleven of those results have rescue paths.
The experiment requires Kernel lookup and no normal return at the send.
Keep handlers and all earlier premises. Reject indexed local overrides
and do not derive a type when every input would disappear. Abrupt.normal
checks the exclusion rule. Abrupt.handler keeps recovery distinct.

Across the full graph, 34 rows changed. Of 13 additional conditional
answers, two come from the enumerated exits and eleven from other rows.
Twelve match simple references and one was untyped. Structural decisions
fall to 3,185 with 359 initial rows and 390 followers. Retaining previous
binding answers requires 701 decisions under the frozen policy, with
333 premise-only answers, 48 followers, 2,852 open and 1,370 local
premise pairs. No lookup or non-return premise has been discharged.

In the original 124 results, 168 implicit sends spelled redirect_to,
render or head occur across 76 targets (41 typed, 30 void, five untyped).
These names alone do not imply a Rails destination or an abrupt exit.

### Response effects and expression values

Run `ruby "$d/chain/responses.rb" ROOT PROJECT`. In both inspected
Action Pack versions the redirect implementation ends with a status
assignment and head ends in true. An ordinary render returns a value
dependent on rendering. Keep render unresolved. Require controller
lookup, wrapper preservation, ordinary completion and an integer
status for redirects. A lexical Controller suffix is only a filter.
Reference void targets are excluded. The comparison does not establish
that notifications, overrides or user-supplied conversions comply.
Responses.redirect composes the assignment result with result-preserving
wrappers. Writing a response alone does not fix the returned value.

Of the 76 earlier targets, 33 changed and 15 gained an answer. Across
the entire panel there were 93 additional premise-only answers (89
redirects and four head results), 91 matching simple references and two
untyped. The structural minimum is 3,050, with 497 initial rows and
387 followers. Preserving the binding answers uses 612 decisions,
426 premise-only rows, 46 followers and 2,850 open. Local review pairs
increase from 1,370 to 1,961. This comparison uses the older panel,
with the first three inputs also replayed on the refreshed references.

### Review units for response contracts

Run `ruby "$d/chain/reviews.rb" ROOT PROJECT` with the reference facts
and results together. Compare the retained ledgers before and after the
response model. Of the 591 additional row/premise pairs, 360 relate to
responses (91 rows, 87 with integer status) and 231 are other checks.
The 91 rows have 127 syntactic sites. Charge lookup at each site and
integer status at each of 122 redirects. If the implementation and
wrappers have uniform contracts within each application and message,
the two shared obligations cost 14 checks. This gives 1,601 untouched
pairs plus 249 local and 14 shared checks, or 1,864 in all. This is a
conditional cost model, not measured human time. A site-based ledger
without sharing would charge 2,104. No application is assumed to share
a proof merely because it uses the same framework version.

The first options hash can supply status even when no explicit status
appears in the second argument. In the inspected Rack version a custom
conversion can participate. Of 122 redirects, 29 have syntactic default
status under ordinary hash and wrapper behavior. Of 93 unknown first
arguments, 89 have route-like spelling. Of these, 47 are implicit named
routes with no indexed conflict, override or extension, 37 report an
override candidate and five use explicit receivers. The 47 would select
the default if their results were known non-hashes. They still require
dispatch and return contracts. No such cost reduction is booked.
Reviews.share isolates the local obligations and Reviews.priority
shows why the first argument matters.

### Trading decisions for shared checks

Run `ruby "$d/chain/trade.rb" ROOT PROJECT REDIRECTING_RB` with the
installed Action Pack redirecting source. All four snapshots passed
the syntax check for the two status guards and the literal fallback.
The check does not establish lookup, wrapper behavior or runtime hash
semantics. For 29 syntactic defaults in one application, replace the
individual status checks by one ordinary-options contract. This reduces
the conditional review ledger from 1,864 to 1,836.

Freeze the 612 retained decisions and permit reinstating any of the 89
previous decisions whose labels exactly match new derivations. For each
count and set of shared fees keep a cheapest partial plan. Replay one
optimum at each count and require identical labels at all 1,084 slots.
The 2,850 open slots remain open. The following are totals of independent
application optima. Weights are scenarios, not measured human time.

| Cost of a decision in check units | Decisions | Checks |
| ---: | ---: | ---: |
| 1 | 701 | 1,382 |
| 3 | 701 | 1,382 |
| 5 | 637 | 1,643 |
| 6 | 628 | 1,697 |
| 7 | 626 | 1,711 |
| 10 | 612 | 1,836 |

The endpoints differ by 454 checks for 89 decisions. The cheapest
plan can mix both approaches. Trade.replace proves substitution by a
finite proof at the same label and Trade.prune proves the additive
dominance step. Exhaustive synthetic comparisons test the optimizer.

### Reverse constraints at the retained frontier

Run `ruby "$d/chain/backflow.rb" ROOT PROJECT`. Follow direct value
sources backward, stopping at known labels. Deduplicate paths by
origin and exclude dynamic message edges. Among 2,850 open slots
only one is upstream of the current answers. Supplying the two other
simple references reaches three in reverse and none extra forward.
Within the open graph 390 slots have downstream consumers and 64 have
multiple consumers. This count ignores whether the consumers are known.

Treating all 849 remaining typed references as hypothetical boundaries
reaches five open inputs with no convergence. Also including interfaces
gives 1,241 boundaries and reaches 41 inputs. Nine have multiple origins,
eight with distinct recorded labels. These counts use no parsing of
complex labels and imply no valid reverse type. Of the nine, five
are fields and one a method result. The three parameters involve case
arms, short-circuit evaluation or a branch plus indirect calls.
The syntax markers describe possible gates, not execution coverage.

Backflow.pull requires a same-value witness for each active use.
Backflow.branches permits a union of intersections across alternative
paths. Backflow.exclusive refutes intersecting every possible use.
This probe adds no label and leaves all review counts unchanged.

### Alternatives within a parameter

Run chain/path_uses.rb with the source and generated project roots. Model
explicit returns, case arms, conditionals and short circuits as syntactic
alternatives. Skip nested scopes, reject detected writes and reflection,
and bound sequential products at 256. This ignores feasibility, exceptions
and hidden exits. Compare names only after grouping by name and arity.
Among open parameters 46 have multiple shared shapes and 61 have multiple
shapes on some path only. Unioning path masks reduces 46 + 28 domains,
leaving zero singletons. Requiring all sends together removes extra
candidates at 3 + 35 sites. Using shared shapes alone gives the same
masks here. PathUses.bounds proves the two inclusions for a nonempty
family, independently of whether the syntax covers actual executions.

### Rediscovering conditional rules

Run ruby chain/discovery.rb. The order is deterministic (no random seed).
For each task enumerate 21 singleton or pair expressions over receiver,
argument, element, String, nil and Array, with 16 possible guard sets.
Start unguarded and branch only on flags absent from a failing example,
ordered by collection length then fault count. Keep minimal forms and
guards under inclusion. The test checks coverage against all 672 pairs
of forms and guard sets across both tasks. Require a normal positive
control. Per task, 96 synthetic Shop executions vary overrides, block
exit, stored field, argument and size. Freeze the form and guards before
96 more executions with a different model, arguments and lengths.
The where fixture simulates a collection query, without loading Rails.

* map then join: String given producer, ordinary exit and consumer.
  Changing either dispatch can return false on empty input. One element
  suffices for a break returning an object whose join returns false.
* where then first: element or nil given producer, consumer and row bound.
  Changed dispatch fails on empty input. A false field fails at length
  one. Empty input prevents dropping nil.

All single and pair deletions admit counterexamples. Pair deletions
allow a single fault. No held-out failures. Discovery.lean proves both
implications in explicit models over arbitrary lists. The producer for
where preserves membership, a stronger condition than materialization.
The model does not verify Ruby dispatch or establish runtime coverage.

Replay with Consumers limited to branch, short_circuit, join and map
gives 14 conditional direct slots (5 matching, 9 unchecked), no followers.
The full six switches still give 25 (16 matching, 9 unchecked).
Relation in union mode gives 6 matching conditional slots and no
followers. These are separate replays of known rules. Increment over
the respective earlier experiments is zero. No observed value supplies
a type. The search proposes contracts for review only.

### Alternative tables

Run chain/backbone.rb on a source root. Each stop contributes a free
set to its union equation. The minimum starts from literal sets and
adds no external bits. The maximum starts full with all external bits.
Both terminate by finite monotonicity. Backbone.sandwich gives the
induction for bounding arbitrary solutions under the two step inequalities
(which follow here by union inclusion). Backbone.fixed projects agreement.
The first minimum iteration from bottom already includes all literals.

Of 3,984 original slots, 192 singleton and 19 small union sets agree.
For every other slot, two simultaneous changes suffice as witnesses:
set all stops to singleton nil in one table and singleton false in
another. Both tables satisfy their equations with no empty slot and
differ at all 3,773 remaining slots. Of those, 306 still require at
least one common atom. Fixing external inputs to the whole domain
previously made all these sets equal at the two extremes. These are
solutions of the union equations only. No claim that arbitrary external
choices correspond to realizable Ruby runs.

### Screening mandatory atoms

Run chain/truth.rb with source and generated project roots. On the
306 flexible slots with a nonempty minimum, 200 have reference types.
The flat parser handles 195, leaving five unsupported, 71 untyped,
30 void and five interfaces. Two apparent omissions of nil come from
transporting the left operand of OR even when falsey. Filter left edges
by truthiness for OR and falsiness for AND, composing nested filters.
Three minima become empty, including both mismatches. The remaining
303 still carry at least one atom. All 195 parsed comparisons now pass
inclusion, three vacuously. No new fixed slots among the 306.

Truth.filter treats the test as the condition for returning the left
operand. Truth.reject needs a genuine lower bound. The right operand
is still included even if unreachable, so a mandatory equation atom
need not occur at runtime. Exact atom comparison also ignores subtyping.
Use discrepancies to investigate modeling assumptions only.

### Gating the right operand

Enumerate all four Boolean selectors per operator, observing operand
identity and whether the right thunk runs. Training on nil and true
leaves one rule each. False, zero, an empty string, an empty array and
a fresh object give the same results independently. Choice.unique
establishes pointwise uniqueness within this grammar. Choice.exactResult
proves the two directions for an independent-operand semantics. Correlated
values or state updates require separate treatment.

Run chain/choice.rb with a source root. The replay uses explicit guards,
independent of synthetic execution. A fresh internal slot represents each
left operand. Allow the right only if a left value can pass through.
This empties eight further minima, leaving 295 of the original 306
flexible slots with required atoms. No maximum shrinks, so the number
of nonempty fixed sets stays at 211. An empty minimum allows external
inputs with no normal result. It does not imply unreachable Ruby code.

### Generated accessors

Run chain/access.rb with source and generated project roots. Expand direct
symbol declarations as synthetic method bodies in the original graph.
Skip duplicate or explicitly defined names. Require standard macros,
stable dispatch, matching field identity, initialization and complete
write and call coverage. The model excludes attribute assignment syntax
from ordinary result calls. A writer with no visible calls contributes
an unknown store. Access.read proves the invariant for initialized
reads in a one-field history. Access.transfer covers immediate readback.

71 readers and 35 writers survive, with one conflict. Outside nested
scopes, 39 readers have 100 syntactically resolved calls, 64 as receivers,
12 as arguments and 24 elsewhere. Only two original slots directly
consume a reader in the graph. No original answers are gained or lost
without decisions. Restoring all simple reference labels as decisions
adds one unchecked original slot. Synthetic slots are excluded.

### Returning reader requirements to stores

Run chain/access_demand.rb with the same roots. Compare demand masks
with and without generated reader requirements on the same expanded
graph. Under uniform-class assumptions 25 components carry 43 distinct
component/name pairs. Exhaustive subset search needs 18 pairs to
reproduce the masks, including one empty result. 17 components shrink
without emptying. Across 15 original fields and 13 other original slots
2,498 candidate memberships disappear, with no singleton component.

The empty result combines a nil-only visible store with a guarded use.
Outside assignments are missing. Adding an unknown input to every writer
(open) removes the conflict. Independently exempting nil from all new
reader requirements (optional) also removes it, with 17 pairs and 2,470
memberships removed. Neither intervention proves the actual paths.
AccessDemand.compression proves mask equality given exclusion coverage.
AccessDemand.guarded permits absent values on a guarded read. The minimum
counts requirements within each component, not trusted type decisions.

### Outside writer routes

Run chain/writer_routes.rb with the source and generated project roots.
Freeze direct attribute assignments with names matching generated Ruby
writers in unique method bodies outside nested scopes. Of 39 occurrences,
12 are direct, one has a preceding single local constructor assignment,
five are unresolved locals and 21 have a field or formal receiver without
a usable simple reference type. The constructor case needs ordinary new,
constant resolution, control flow and stable binding assumptions.

Group the 21 by receiver slot under a single-owner hypothesis. Intersect
declaration owners per group. With Ruby macros alone, three groups
covering 12 sites have one candidate, one site is ambiguous and eight
sites conflict. Adding direct symbol attribute declarations as possible
writers gives four singleton groups covering 20 sites. Linking a formal
to its only visible source field leaves four singleton groups covering
all 21. Four nonempty name checks reproduce the four intersections.
This is a minimum within separate groups, not four sufficient type
decisions. WriterRoutes.shared requires the shared owner and coverage.
WriterRoutes.outside shows how one additional compatible owner defeats
uniqueness. Inheritance, custom writers, dynamic definitions and unseen
calls are unverified. No actual class or type is inferred.

### Wider owner search

Run chain/writer_lookup.rb with the same roots. The 21 unresolved
assignments are confined to one project. Search all 8,161 recorded
classes there for positive method entries along recorded ancestor
lists. Four linked groups still have one candidate each, all matching
the declaration experiment. Eight of 12 group/name pairs already yield
one candidate alone. One group changes under a single-name deletion.
Four individual checks compress to three distinct name lookups by
exhaustive shared subset search. This measures cache reuse only.

WriterLookup.identify requires each observed send to be covered by
a recorded ancestor definition and all requirements to hold for one
actual class. Neither assumption follows from a positive cache entry.
A synthetic subclass shows how inherited methods destroy uniqueness.

### Ordinary receiver intersections

Run chain/ordinary.rb with the source and generated project roots.
Use explicit receivers resolvable to a field, formal or local method
result outside nested scopes. Ignore safe calls and attribute writes.
Combine message names per slot without path or arity checks. In the
recorded class universe 754 profiles yield 143 singletons, 48 pairs
or triples, 555 wider sets and eight empty sets (five missing names,
three conflicts). Minimum distinguishing name counts are one for 126,
two for 15 and three for two. Among the 143, simple reference labels
agree in 37 cases and 106 are unchecked. Allowing one additional
compatible outside class destroys each positive singleton.

Hypothetically supply 129 renderable singleton decisions on unresolved
original graph slots. Nine decisions support 12 further slots, all
unchecked. To reproduce the entire resulting table, force each decision
whose row cannot derive its label even with every source restored.
Search remaining subsets in order of size. All six optional decisions
can be dropped, leaving 123 decisions and 18 followers. This minimum
is restricted to subsets of the 129 with their frozen labels. The graph
has no dynamic message edges in this run. Ordinary.forced states the
necessary condition and Ordinary.transfer requires valid initial labels
and label-preserving edges. No lookup completeness is established.

### Distinguishing robustness from disjoint support

Run chain/resilience.rb with the same roots. Partition rival class bits
by the number of names they lack. The first populated layer gives the
minimum deletions to admit a rival. Of the 143 singleton profiles, 84
lose uniqueness on one deletion. The other 59 include 28 typed, 11
untyped, ten interface and ten absent reference slots. Enumerating
bipartitions shows that 58 have two disjoint sets of names that each
isolate the same candidate. Resilience.survives proves the one-deletion
implication. The converse fails even for three names, each shared by
the chosen class and a different rival. Any pair suffices but two
disjoint pairs cannot fit. Disjoint names may share an implementation
or an invalid assumption. They do not establish independent evidence.

### Removing entire caller methods

Run chain/context_groups.rb with the same roots. Apply the same deletion
and partition checks to masks intersected per enclosing method. This
uses Resilience.survives with caller keys as the requirement domain.
Of 143 singleton profiles, 55 have multiple callers. Removing any one
caller preserves uniqueness in 38 (18 typed, 11 untyped, nine absent).
There are disjoint isolating caller groups for 37 and two individual
isolating callers for 30. Deleting any one name and deleting any one
caller both preserve uniqueness in 36. Only name deletion succeeds for
23, only caller deletion for two and neither for 82. The synthetic
test separates the two directions. Multiple callers can repeat the
same name, and many distinct names can come from one caller.

### Removing a caller and a name together

Run chain/cross_drop.rb with the same roots. For every caller and
name pair remove the entire caller and that name everywhere, even
if their intersection is empty. Eight of the 36 separately resilient
profiles survive, all in one application. CrossDrop.criterion equates
rival exclusion with a surviving witness for each rival. Existence
of the original candidate is checked separately before deletion.

Seven renderable hypotheses are on original graph slots. All seven
are needed to reproduce their full hypothetical closure. Four support
five additional parameters (four interface labels, one untyped).
Both typed field references allow nil alongside the surviving class.
No result is verified. Stability of message lookup cannot show that
a field always has a non-nil value, including before initialization.

### Independent nil alternatives

Run chain/nullable.rb with the same roots. Keep the five derived
parameter slots fixed and allow nil in addition to the proposed class
on each of the seven field decisions independently. Forward the extra
bit along identity inputs, stopping at decisions, and check against
stored decision provenance. The 128 subsets yield 16 distinct patterns.
Only eight subsets leave all five unchanged. No parameter stays
non-nullable throughout. Four field checks are necessary and sufficient
to keep all five unchanged in this model. Nullable.exactChecks proves
the condition using a single unreviewed input as a counterexample.
Three parameters have some send without a recorded NilClass entry.
That does not imply execution of the send on a nil argument. This
sensitivity analysis ignores guards and correlations. It does not
establish either nil reachability or the proposed classes.

### Non-nil evidence at the argument read

Run chain/field_gate.rb with the same roots. Walk unique instance
method bodies outside nested scopes. Track direct truth checks, simple
predicates, early returns and constructor assignments. Forget facts
across calls, constant lookup and unsupported forms. Among 217 direct
field arguments, 35 match original local formal shapes and seven feed
the five earlier targets. None retain a fact in the strict pass.

A sensitivity pass assumes ordinary sends and simple constant reads
preserve fields. It also considers normal zero-argument sends absent
from the recorded nil ancestry as non-nil witnesses, assuming complete
lookup and no dynamic handling. This leaves 16 prior sends, three
truth checks and one constructor. Only two reach local formals. One
prior send covers the only observed input of one of the five targets.
The other six argument reads lack evidence. FieldGate.pass requires
both rejection of nil and preservation until the read. Equality of
source tallies does not establish complete dispatch coverage. No
signature change follows from this experiment.

### Field arguments beyond required positionals

Run chain/field_routes.rb with a source root, then repeat with --compare
after the root. Match direct positional fields and direct symbol-keyword
field values using Binding.match. Of 217 positional and 55 keyword
occurrences, 39 and 23 respectively match. Four positional and all
23 keyword matches lack a corresponding original field-to-formal edge.
The receiver is unresolved in 90 cases and the destination is outside
the local definition index in 118. Two further shapes are unsupported.

The earlier extended binding graph already contains a corresponding
source edge for 26 of the 27 occurrences. Among 15 distinct targets,
four have blockers, one has mixed sources and ten have field inputs
only. Eight of those ten refer to a single field each. Ten distinct
unresolved field labels would cover these direct input obligations,
subject to agreement. Their barriers include five receiver, three
external call, three missing input and two complex store incidences.
No new labels follow from matching alone. Binding.exactInputs still
requires every supplied and omitted case, including other call sites.

### First recorded destination for outside field arguments

Run chain/field_lookup.rb with the same roots. Search the instance
or singleton chain in order, stopping at any missing table. The model
for new assumes ordinary construction and looks up initialize. Match
local paths only against a prebuilt index of Ruby files inside the
source root. Require one definition in that file with matching owner,
name, first line and actual binding. Do not execute the sources.

Of 118 field arguments outside the original definition index, seven
resolve to three indexed inherited formals. Another 17 resolve to four
formals outside the original input scope. Keep those four separate.
82 have gem locations, two have unmatched application locations, one
has a different source location and nine have no usable location or
entry. FieldLookup.before proves that success skips only known absences.
The recorded chain, constant identity and complete caller coverage
remain assumptions. A matching argument alone supplies no signature.

### Gem argument packing

Run chain/gem_inputs.rb with source, generated project and local gem
roots. Read only Ruby sources identified by frozen gem locations inside
the local gem tree. Of 82 occurrences, 44 lack an exact matching def
at the recorded line. Four have an ordinary binding. Of 34 rejected
by ordinary binding, 12 are values inside a positional hash, six are
rest elements, four are inside hashes in rest arguments and six are
forwarded. Six remain opaque. The 28 packing occurrences have nine
distinct within-project combinations of owner, entry, file contents
and role. These are possible shared checks on argument packing only.
GemInputs.packed and rest require element-level predicates. A container
shape or a forwarding signature alone gives no such evidence.

### Generated argument handlers

Run chain/generators.rb with one source, project and local gem root
triple per application. Revisit the 44 locations without an exact def.
Classify the recorded line using block sends or a delegate call. This
is a search heuristic. Inspect the bodies separately before modeling
them. Exact block parameter and body slices or delegate call slices
yield four groups across all applications. Two scope forwarding shapes
cover 11 occurrences and one delegation shape covers four. A shared
route helper block covers 29, despite two different wrappers.

Three route occurrences precede the last argument, one is a keyword
value and 25 occupy the last position. The observed helper removes
a trailing hash or controller parameters object, converting the latter
to a hash. Generators.earlier and lastRole model normal completion of
that split. Equal text does not establish equal captures, conversion
behavior or final handler contracts. No type follows from position.

### Converging destinations for unknown receivers

Run chain/converge.rb with source and project roots. Of 90 direct
field arguments with unresolved receivers, 46 have several recorded
instance destinations. For 39 a single recorded class supplies the
entry and for five several classes share one entry. The five shared
entries point into gems. All 44 singleton families have no detected
instance gap. Of the 39 application occurrences, 32 pass the local
definition and binding checks, reaching 26 original parameter slots.

Adding module and class objects as possible receivers introduces
different entries for five occurrences and lookup gaps for all 44.
The singleton-chain gaps disappear when checking only keys with
ordinary ASCII constant paths. Excluding other keys has no established
runtime justification. Lookup.resolved still needs actual dispatch
coverage. No edge is promoted. A synthetic test includes a class
method competing with a shared inherited instance method.

### Inserting conditional field inputs

Run chain/insert.rb with source and project roots. Assume the recorded
instance family is exhaustive for these calls. Insert all 32 proposed
edges, replacing only no-visible-call markers. Six of 18 input fields
need new unknown rows. Of 26 targets, 21 had no visible calls. All 26
still lack inputs. Both original and extended binding graphs gain,
lose and change zero answers, including when simple reference labels
outside the targets are restored. Insert.addInputs explains why a new
input can invalidate an old answer. A synthetic example loses two.

As a connectivity probe give each field a distinct synthetic label.
Nine field labels feed 20 added direct answers. Four of those fields
were absent from the original graph. Using one common label instead
allows 21 direct answers requiring 11 fields. Neither probe adds a
follower. Each required field occurs directly on a target, dropping
any one from the full seed set loses an answer and the reported subset
suffices. Insert.requirement states the input obligation. The probes
do not justify any label or establish a global minimum.

### Sharing an optional field contract across descendants

Run chain/lineage.rb with source and generated project roots. For fields
without a visible store collect same-named writes in the recorded instance
ancestry. Group by the full set of writer slots, keeping every input.
Among 17 fields with no visible store, 15 have ancestor candidates.
One group in one project has 13 fields and two writer slots. Four fields
are new to the expanded graph. These slots represent a common contract
on separate objects, not a single shared mutable location.

Both writer reference labels are identical optional unions. Freeze them
as two hypotheses. A synthetic label tests reach, then a separate pass
requires every input to carry the entire contract by identity, with no
literal, barrier or message transfer. Excluding intermediate fields,
eight slots pass on the original graph and 25 on the expanded graph
(24 parameters and one further field, 18 interfaces and seven untyped).
Removing either hypothesis loses all 25. The two-input minimum is only
for this fixed pair. Lineage.transport permits an initial nil and
preserves the optional bound. It requires all actual writes and transfers
to be covered. No signature is validated or narrowed by this result.

### Challenging the 25 optional transfers

Run chain/challenge.rb with the same roots. Revisit all call nodes in
the parsed application, including callbacks and nested blocks. Match
by name and argument shape, restricting new to matching final constant
names. This can overcount unrelated receivers. The 24 formal slots
have 37 matching field inputs with the original multiplicities and two
further inputs, one in a validation block and one forwarded local.
A lexical scan of ERB and builder templates flags 17 mentions for six
formals. One overlaps the two Ruby concerns. Holding back their union
leaves 18 provisional paths. Challenge.exclude propagates holds through
required inputs. The three visible field writes match by count in the
scanned ancestor scopes. Neither counts nor lexical matches establish
identity, runtime reachability or completeness. No labels are accepted.

### Checking template argument shapes

Run chain/view_inputs.rb with source and project roots. Extract Ruby
chunks from simple ERB tags without running templates. All six flagged
ERB files parse in this restricted model. The 17 mentions match calls
with compatible argument shapes on six formals. Each supplies a field
of the expected name, with no direct write detected in the same template.
The extractor is not a general ERB compiler. Matching syntax cannot
establish the render context, dispatch or indirect writes.

In the relevant local Rails sources, view_assigns collects unprotected
instance variables, view_context passes the result to the constructor
and assign sets instance variables on the view. ViewInputs.snapshot
allows copying the bounded value or leaving an absent field, provided
the value remains stable until read. ViewInputs.nameOnly shows why
matching names alone fail. Keep all six holds until those obligations
are covered. Even discharging them would leave two Ruby-side holds.

### Following omitted inputs

Run chain/alternate.rb with the same roots. One callback argument has
a matching direct belongs_to declaration and first recorded generated
association reader. Its result requires a separate bound. The other
argument reads an enclosing required formal with matching lexical depth
and no detected rebinding. One Ruby call supplies a field in the shared
group. Two template calls supply same-named fields. The callback
classification uses a lexical class name and assumes the validation
receiver and generated method identity. Neither classification proves
coverage. Alternate.join isolates the missing callback obligation and
Alternate.captured requires a stable binding. All seven holds remain.

### Shared writers beyond argument passing

Run chain/readers.rb with source and project roots. Count explicit
instance field reads in unique instance methods outside nested scopes.
Among 1,223 reads of 302 lexical fields, 66 fields have no visible
local store. Ancestors offer candidates for 52. Across three apps,
48 fields share writer sets with another field, covering 273 reads
in 144 methods. Their union contains nine writer slots. These are
obligations for review, not inferred labels.

Also project each body to named classes whose recorded first instance
entry matches the owner and name in application code. Within shared
groups this counts 2,185 class/read combinations but only 345 distinct
source reads. In 54 the lexical method owner is itself among possible
writers. Nine have different writer sets in different shared groups.
This projection excludes unshared and incomplete contexts. Readers.pooled
requires the union across all possible contexts, including excluded ones.
Do not add lexical and projected counts or extrapolate coverage.

### Rechecking shared reads against other receivers

Run chain/pool.rb with the same roots. Freeze both previous selections
and include every recorded class whose instance ancestry contains the
defining owner. For direct dispatch exclude known competing entries,
keeping unknown lookup outcomes as uncertain. Readers.pooled requires
all candidate writes. In the lexical selection, 264 of 273 reads retain
their writer sets. Nine need another writer, raising the union from
nine to ten. For the contextual selection, 307 of 345 retain their sets,
34 need additional writers and four have a receiver without a visible
writer. The union grows from 20 to 30. These selections overlap.

Allowing overrides to reach the inherited body adds writer obligations
at one lexical and two contextual reads, without growing either global
union. This is a sensitivity test for super or indirect dispatch.
Neither projection covers classes absent from the recorded ancestry,
runtime changes or writes outside the source model.

### Writer budget for the lexical selection

Run chain/store_budget.rb with alternating source and project roots
for all four apps. Pool even overridden contexts, allowing indirect
entry. Keep app identities distinct. For each of 1,024 subsets count
source reads whose entire observed writer set is included. Of 273 reads,
87 need one writer and 186 need two. Maximum counts at budgets zero
through ten are 0, 47, 176, 223, 233, 242, 251, 260, 267, 271, 273.
The optimum at every budget is unique. All 176 reads at budget two
require both selected inputs. The best singleton is outside that pair.
StoreBudget.pair and missing state this joint requirement.

Six writer slots have comparable simple reference unions. Adding nil
for possible fresh objects, the resulting bounds agree within each
covered read. These assumptions cover 204 reads touching 41 fields
and 128 methods. Adding zero to four other writer assumptions gives
maxima 204, 251, 259, 269 and 273. This is a structural review budget,
not proof of label validity or a count of newly typed slots.

### Where the best pair goes

Run chain/read_roles.rb with the same four alternating pairs of roots.
Classify the selected lexical reads by immediate use. The 176 reads
touch 107 methods and 28 fields. There are 77 positional and 14 keyword
arguments, 63 ordinary receivers, six safe receivers, two negations,
one field assignment, four short circuits, seven conditions and two
other pair values. Of 91 arguments, 23 match lexical formal shapes,
53 need receiver resolution, 14 lack a local destination and one has
complex formals. The best singleton covers 38 receivers and nine
arguments but neither field has an original graph row.

The pair has eight represented fields in the original graph. Replaying
a synthetic common label reaches six parameters and one field, all
through identity inputs. On the expanded graph, 12 fields overlap the
earlier 13-field group and reach 24 slots. One field outside this
selection reaches the remaining slot. The other 16 selected fields
have no row even after insertion. These are field-level probes that
can reuse other occurrences of the same field. They do not discharge
the seven holds or establish dispatch and write coverage.

### Deriving the two writer hypotheses

Run chain/store_origin.rb with source and project roots. Construct
writer obligations with an empty reference inventory. One direct
where-to-first and one conditionally assigned local from find_by
produce the same model-or-nil bound. Both subsequently agree with
simple reference labels. The other eight writers are unsupported.
All 176 reads of 28 fields have both input shapes in the recorded model.

The find_by check uses a constant, a single keyword hash and recorded
class, fallback and specialized relation lookup. The local starts nil
and may retain that value when assignment is skipped. StoreOrigin.combined
assumes the cached query, fallback and first contracts on normal returns.
The syntax check cannot establish stable binding, constant resolution,
runtime dispatch, absence of indirect writes or complete object histories.
This replaces two guessed labels by explicit conditional obligations.
It does not remove the seven holds or validate a signature.

### Testing query origins beyond the selected writers

Run chain/query_inventory.rb with the same roots. Among 517 field rows,
506 have a visible store in the graph. Six pass the optional origin
check, all in one application. Four use where then first and two use
a local from find_by. All six match reference labels after extraction.
This includes the original two examples. Two more fields mix recognized
and unrecognized writes. A third combines two models and cannot use
a single model tag. StoreOrigin.combined requires a common bound.

Across 71 syntactic find_by sends in the input, 27 pass the direct
lookup checks. Remaining receiver shapes are 29 calls, 12 implicit,
two variables and one rejected constant. Successful lookup alone
does not establish a field bound or identify the eventual use.

### Relation receivers of find_by

Under stable constant resolution, recorded dispatch and standard model-preserving
query contracts, two where and three preload expressions in two applications
give optional model bounds. Of 29 call receivers, 23 have an indirect producer
and one uses another method. No additional field passes the all-writes check.
A later find with an unknown argument can return a collection. Do not carry
the optional scalar bound through that reassignment without a scalar contract.

### Query return to field

Run chain/query_return.rb with a source root and cached project. Reject explicit
returns, blocks and nested definitions. Local tails also require one direct
assignment and stable locals. Across four inputs one preload query reaches one
method result and one field with a single visible write. Both optional bounds
agree with existing signatures. Neither is a new unconditional result.
QueryReturn.lean proves the normal-result bound for arbitrary preserving
relations and covered field histories including initial nil. Constant resolution,
dispatch, query selection, field identity and complete writes remain premises.

### Shared receivers before indirect queries

The 23 indirect roots comprise eight implicit, seven field, five constant
and three local roots. Under the recorded receiver and complete writer
premises, two conditional writer bounds support four lexical fields and
five calls to one generated association reader on the non-nil branch.
Exclude calls inside nested scopes. The reader identity does not establish
collection cardinality, element class, subclass dispatch or finder semantics.
Count these as five sites, not five inferred signature slots.

### Joining a collection query with a direct query

One explicit has_many class_name, consistent recorded subclass readers and
two finder lookups cover five conditional expression bounds in one input.
Assume effective declarations, model-preserving scopes, stable dispatch and
complete stores. Four setter arguments remain open at the destination.
One branch joins a direct finder at a single assignment with two graph edges.
The return and field bounds both agree with existing signatures. The field
check conservatively requires a unique write spelling across the entire input.
QueryReturn.joinedField allows different relations on the two arms.

### Inverting setter calls

Four inputs share one writer spelling and optional value bound across three
lexical receiver fields. Assuming a single recorded Active Record class per
field and successful lookup, each field has four candidate classes (64 tuples).
Restricting to generated association writers leaves two each (eight tuples).
This counts name-based hypotheses only. Neither acceptance of the input nor
actual runtime feasibility follows from a name match. In the independent
binary model QuerySetter.lean proves all three field decisions necessary
and sufficient. Other constraints can invalidate this independence.

### Intersecting receiver demands

Across the three setter receiver fields, 35 additional field/message pairs
reduce 64 tuples to two, or eight to one with generated association writers
only. Each field needs just one extra message to reproduce its full intersection
(24 such witnesses in total). The minimum counts messages, not type decisions.
The remaining binary choice needs one field decision in the broader model.
Assume one non-nil model class per lexical field, complete recorded lookup
and successful dispatch of every selected message on that class. Dynamic
methods, unreachable calls and mixed field values can violate these premises.
No application signature is inferred unconditionally. The subset solver is
checked against exhaustive search on 512 synthetic constraint sequences.

### Auditing the model restriction

Across 573 lexical field keys (graph, demands and reads), 346 have no selected
ordinary message and 227 have demands. Of those, 57 have no recorded model
candidate, 83 have several and 87 have one. Widening to recorded named classes
removes uniqueness in nine of the 87. Of the remaining 78, 26 match the
existing nominal class ignoring nil, 13 match only after projecting away
unsaved state, 24 are untyped and 15 lack a signature entry. All 45 comparable
model singletons agree at the nominal level. No conclusion follows about
nullability, state, missing methods, completeness or the 42 unchecked cases.
An index stops at missing ancestor data. A unique indexed hit can still hide
other receivers. These are review candidates only.

### Independent query origins for unchecked fields

Of the 39 unchecked model singletons surviving named-class widening, 13
match optional query bounds for all recorded ancestor writers. They reuse
one previously studied two-writer group. This is a cross-check, with no
incremental coverage. One field matches partially, 24 have no recognized
origin and one has no recorded writer. Among 25 incomplete writer sets,
seven stop at receivers and five at parameters. Both directions share the
lookup snapshot. Neither establishes complete writes or actual dispatch.

### Finder argument shape

Seven receiver-only barriers cover ten assignments. Four fields include
a find with a direct parameter read or a disjunction of such reads. Two
have only that shape. Across the four sources, 22 of 23 explicit-receiver
block-free find calls directly assigned to instance variables in scanned
unique instance methods have that parameter shape. This is syntax, with no
guarantee of Rails dispatch, request reachability or scalar keys.
QueryCardinality.lean models normal finder outcomes. An empty array can
return an empty batch, while a nonempty array can encode a composite key.
Even perfect receiver identification leaves a scalar-result obligation.

### Direct member path evidence

QueryPath matches two standard and two custom member actions among 22
parameter-shaped finder assignments. Nine other id reads have no direct
match, eight use other keys and one uses a fallback. Matching establishes
a possible path only. Assume the selected route supplies a scalar id, path
parameters take precedence, the key survives unchanged and the finder
contract holds. QueryCardinality.memberBound then gives a scalar normal
result. A truthy array on the left of a fallback can bypass the path id.
No claim covers alternate routes, callbacks, or direct Ruby invocations.

### Callback path witnesses

All 18 remaining assignments have a lexical before_action registration.
Nine omit filters and one restricted callback is declared in an included
block. Eight direct registrations name 18 action pairs with a matching
member path each. Seven sites use id directly (16 pairs). One uses an
earlier fallback operand that can bypass id (two pairs). Together with
the four action sites this yields eleven conditional path witnesses.
A witness is existential per action. Alternate routes, concern inclusion,
callback changes, parameter mutation and non-request callers remain open.

### Nested resource keys

Five unfiltered direct callbacks have ten locally defined action matches.
Every indexed resource alternative supplies the selected key for these ten
matches. Four callbacks use a parent key and one uses a member id. This
raises conditional path witnesses to 16 of 22. Assume regular inflection
by adding or dropping a trailing s. The index covers a restricted DSL
subset and excludes shallow routing and custom parameters. Unindexed paths
and inherited actions remain unknown. Competing indexed paths missing a
required key disqualify the corresponding action.

### Included callbacks across controller classes

Five callback sites expand to 17 recorded class/site contexts. All resolve
the callback to the concern and have the selected key on indexed paths.
Of 53 context/action pairs, 47 resolve to an application method. Four
contexts have at least one action gap. Only three sites pass the stricter
check across every recorded context. Missing methods can include implicit
rendering. Method presence alone does not prove public action availability.
The route index also recognizes literal namespaces, explicit controllers,
simple GET captures and regular ch/sh/x plurals under conventional inflection.

### Joint path and finder dispatch

PathFinder uses the same recorded dispatch and indexed action checks for
direct actions and callbacks. Of 22 sites, four have gaps and one uses a
fallback. Of 17 supported sites, nine use indirect receivers. Eight use
model constants with recorded core, querying and relation finder dispatch.
Their seven lexical targets include two nominal matches, three matches
after unsaved-state projection and two untyped fields. This compares normal
expression outcomes only. It does not cover other assignments or guarantee
that the indexed paths exhaust the actual callers.

### Alternate stores on untyped finder targets

Two untyped fields have nine visible assignments across their recorded
ancestries. Two path-supported writes leave seven obligations. One field
also uses a constructor outside the expected inheritance lookup and a
creation call requiring argument shape evidence. The other uses three
helper results and two predicate queries. No indexed competing show path
missing id was found. Neither field is covered by path evidence alone.
Lookup categories describe review obligations and do not establish results.

### Sharing a helper contract across fields

A mixed query and helper field suggests a model-or-nil helper contract.
This is a hypothesis only. A second field can reuse the same lookup owner
and method under that contract. In one input, five helper assignments plus
three conditional queries cover eight visible writes on two fields. One
nominal signature agrees and one is untyped. Require complete stores,
stable dispatch, unchanged scalar path input and standard query semantics.
QueryReturn.sharedHelper proves the common conditional bound. mixedWrites
illustrates why a query assignment alone cannot justify the helper contract.

### Declaration-based helper candidates

HelperMapping supplies proposals from a single top-level devise_for declaration,
regular inflection, recorded model ancestry and generated helper provenance.
It does not consult target fields to select the model. This reproduces the
same two conditional fields and eight writes. One same-named cache assignment
has no overlap with recorded helper receiver ancestry. QueryReturn.cachedHelper
requires both cached and supplied values to respect the model-or-nil contract.
Mapping evidence does not establish either runtime premise.

### Opaque model constructors

Of 142 recorded Active Record classes, 37 have an own new entry with no
source location above the standard inheritance implementation, 104 resolve
to the inheritance module and one has another result. The 37 account for
17 constant-receiver new sites and ten create or create! sites in two inputs.
These are syntax counts. The Rails schema-load optimization can install
Class#new directly and schema reload can remove it. The snapshot cannot
prove that history. Rebinding Class#superclass under the same name gives
the same owner and location marker with a different result. Original names
separate this synthetic pair but are not a general identity proof.

### Conditional allocation reach

Assuming ordinary allocation for the opaque group, 12 of 17 new sites
enter the lexical equations, targeting 11 results and seven fields.
Relative to the branch and short-circuit baseline, 11 results and two
fields close, with zero additional downstream slots. Twelve agree after
projecting away unsaved state and one result is untyped. Standard creation
with literal attributes adds one site. Assuming scalar attributes adds
three more, with no additional closed slots. Explicit arrays are excluded.
No constructor identity or application signature follows from this trial.

### Joint allocation and path evidence

All eight subsets of three rule families were evaluated on the same graph.
Of five field targets left open by new, one requires new and path evidence,
two require new, creation and path evidence, and two remain open. Both
three-rule cases also assume scalar creation attributes. The three results
are in one input. Two match the nominal class after state projection and
one is untyped. No additional argument or return slots require combinations.
Minimal rule sets are relative to these switches, not independent type
decisions. The trial assumes ordinary allocation and complete lexical writes,
and extends path witnesses to all relevant executions conditionally.

### Scope preservation sensitivity

Starting from the full allocation/path trial, one direct keyword where
scope adds one field and one method result. Assuming preservation for an
unverified named scope adds one result in another input. Assuming it for
two calls to application code adds two fields and two results. The seven
nominal comparisons agree, including two after state projection. These
are cumulative increments with distinct premises retained on each answer.
A generated scope can return a different relation. Only the first group
has a direct filter shape, still subject to standard dispatch and scope
semantics. No opaque scope is certified by the trial.

### Composing relation bounds

ScopeComposition.lean proves model membership for arbitrary trees of
filters, alternatives and duplicate elimination over bounded row sources.
The branch theorem specializes this to a direct filter or a union with
associated rows followed by distinct and scalar selection. Both custom
calls in the previous trial match this pattern, reclassifying the same
two fields and two results without adding slots. The source matcher checks
the named filter and recorded proxy and relation methods. The association
element type, normal query semantics and effective runtime dispatch remain
premises. The theorem concerns possible rows, not SQL bag equality.

### Through associations

Among 27 indexed top-level model/reader pairs with explicit through options,
ten match in four inputs. Nine stop at the outer declaration, seven at
the intermediate association and one at the endpoint. Require recorded
generated readers for all three links, a direct collection and a singular
belongs_to endpoint. The previous branch has a matching association on
the proposed receiver class. Receiver identity, regular inflection, effective
declarations and standard dispatch remain premises. throughSelected proves
the conditional branch result from the two component membership bounds.

### Through options and intermediate filters

The extended matcher retains the original ten and matches all nine prior
outer holds in one input. Two use literal source types on declared polymorphic
endpoints, three have explicit class names agreeing with endpoint targets,
and four use scopes. Two of the four additionally need intermediate autosave
or filter handling. Of 27 indexed pairs, six now stop at the intermediate
link and two at the endpoint. The 19 matches assume standard scope operations,
reflection and type discrimination. They are not unconditional field labels.

### Recursive through chains

Following both intermediate and endpoint associations retains all 19 prior
targets and adds five. A literal English irregular inflection adds one more.
The 25 matches assume effective declarations, standard association semantics
and the selected inflection rules. One missing intermediate declaration
and one collection extension remain open. Cycles stop at a repeated
owner/reader pair on the current path. ScopeComposition.chainBound proves
the endpoint bound for arbitrary finite chains given each link contract.

### Reader uses and yield boundaries

For 25 conditional through targets, 73 same-name zero-argument calls in
unique methods outside nested blocks split into 36 unresolved receivers,
18 different owners and 19 matches across seven declarations. Fourteen
use lexical self and five require existing exact signature labels. All
19 feed another receiver. Four have explicit single block parameters,
seven pass a symbol and eight have other consumers. These are candidates
for a yield contract. None is a direct signature slot. The scan assumes
lexical identity and does not infer dispatch from a name alone.

### Yield result boundaries

All eleven selected consumers match recorded proxy method owners. Seven
symbol maps reach a generated attribute reader (three rely on receiver
signatures). Four explicit blocks comprise two selects, one reject and
one each. None directly returns the consumer expression. One enclosing
method has only literal boolean exits and agrees with its signature even
without association evidence. Count zero incremental method labels.
ScopeComposition proves list map and filter bounds under normal collection
semantics. Mapping requires a separate reader contract. A non-null column
alone cannot establish the in-memory value for unsaved or modified records.

### Shared generated receivers

The 36 unresolved uses split into 14 generated current-attribute reads,
12 field reads, five locals and five other calls. One application has 13
uses of one generated reader, including six finder consumers. Either of
its two required names alone has one recorded named class candidate.
The other application has one use with four named candidates, two models
and one indexed through owner. Restricting to through owners can manufacture
uniqueness. Neither lookup provenance nor the demand index proves the
stored value, nil exclusion or closed-world dispatch.

### Generated attribute writes

For the 13-use group, method bodies contain one direct assignment, one
internal assignment and one scoped binding. The binding reads a generated
association whose declared default refers back to the same attribute.
The one-use group has two direct and one internal assignment. These are
syntactic candidates, excluding indirect writes outside the scanned forms.
CurrentStores.lean proves preservation through nil reset, bounded external
writes, copying an already bounded value and restoring a prior value.
A default can preserve an invariant without establishing it. Persisted
association values still require a separate bound. No non-nil claim follows.

### Paused finder survey

Of six syntactic finder uses under a single candidate domain, two feed
field assignments and one each feeds a call, fallback, local assignment
and argument. No field or signature is credited. Path coverage, other
writes and external inputs remain open. Stop this line here.

### Decision frontier for pure transfers

Run chain/supports.rb with the four source/cache pairs in order. It prints
each aggregate budget through 10%. Keep the location proofs and optimal
witnesses in memory. The denominator is 3,934 original non-initializer
slots (initializer arguments included). Unwritten fields serve as bridges
only. Every edge must transport a source without dispatch. All premises on
edges, identical contracts at joins, closed stores and valid ancestry are
assumed. There are zero unconditional gains. Of the known 25, seven remain
on hold and 18 provisional, zero verified.

Keep the inclusion-minimal sets of decisions for each slot by least fixed
point, including decisions on intermediate slots. Remove self proofs when
scoring. Intersect proof rows to enumerate nonempty closed sets with
positive support. Count distinct targets, distinguishing occurrence in a
proof from sufficiency. Link all decisions in alternative proofs of each
target and the target itself if selectable elsewhere. Scores then add
across components. Exhaust each component and combine by budget convolution.
Greedy takes the largest positive net gain with stable traversal ties.
Both scores exclude decisions, bridges and duplicate paths.

Writer-only choices reach 45 targets with 46 proofs. Across all slot
kinds, 260 targets have one proof, 33 have two and four have three.
237 closed sets occur. The leading pair suffices for 25. The best
singleton reaches seven. Components have at most five relevant decisions.
The ceiling of 297 at 229 decisions is 7.55% of the population, leaving
1,277 to reach 1,574 followers even with 393 decisions. This comparison
isolates transfers and does not credit any separate baseline.

| Budget | Optimal followers | Positive greedy |
| ---: | ---: | ---: |
| 1 | 7 | 7 |
| 2 | 25 | 13 |
| 3 | 32 | 19 |
| 10 | 65 | 46 |
| 25 | 98 | 77 |
| 50 | 138 | 114 |
| 100 | 188 | 164 |
| 200 | 284 | 255 |
| 229 | 297 | 255 |
| 393 | 297 | 255 |

### Static symbolic union frontier

The third run admits literal and construction sources. Known inputs carry
symbolic decision tokens plus fixed tags, joined by union. Replay every
optimum from scratch against the equations and compare target sets.
Results assume supplied contracts cover all normal inputs, complete
producer lists and all local edge premises. No production types follow.

Of 3,934 locations, 211 have decision-free expressions (200 also pass
the existing agreement filter), 317 have nontrivial proofs, 11 are
excluded bridges and 3,395 have no proof beyond a direct decision.
There are 387 minimal nontrivial proofs and 299 nonempty supported closed
sets. The top pair adds 25 transfer results and two mixed unions. At 247
decisions the maximum saturates at 317 (284 pure and 33 mixed in one
witness). Positive greedy saturates at 274. Even the optimistic expression
model lacks 1,756 baseline and 1,257 following locations against 50/40
percent rounded to nearest. The 393-decision budget leaves 146 unused
for maximizing followers. The three largest single-stop groups are
receiver (821), external call (581) and parameter shape (406).
A reason shared by several rows is not a shared type contract.

### Unknown stopping budget

Run chain/prefix.rb on the same inputs. Compare a single irrevocable
order against the separate optimum at each budget. Rank additional
bundles of size at most two by net new followers per decision. Within
each bundle take the larger immediate gain first. Across disconnected
components density is a weighted average, so search each separately.

The first two budgets force worst additive regret at least seven.
Enumerate every within-component pair in its better order. Across
components the best two singleton scores simultaneously maximize the
first and second gains. Waiting cannot improve the bound. On both
datasets the width-two policy attains seven across the whole curve,
certifying minimax regret here. In the union model its first gains are
0, 27, 34, 40 and it ends with 312 followers. Width one ends with 274
and worst regret 43. Starting with the best singleton then committing
to the pair yields 7, 7, 34, 40. These are empirical policy comparisons
for symbolic contracts, with no guarantee on unseen graphs.

### Does lookahead still help without the winning pair?

Run chain/robustness.rb on the four pairs. Remove every credited target
of the optimal two decisions, including its alternative proofs, from the
objective. Keep all inputs available. Compare prefixes at the same cost
through positive greedy's last step. Separately enumerate every tie for
positive marginal density inside each component. Local traces can be
interleaved by highest next density, so terminal extrema add.

At 209 decisions the full comparison is 274 greedy, 299 width two and
299 optimal. Without the 27 targets all three score 272 at 207 decisions.
Up to that budget the deterministic width-two advantage ranges from zero
to one. Across individual inputs the matched endpoint gains are 0, 0, 0
and 25. The large equal-cost gain is concentrated in one input.

With extra decisions, terminal scores after omission are 272 greedy,
285 to 286 width two across ties, and 290 optimal. The extra reach
reflects the ability to continue after immediate positive gains run out.
This is a sensitivity check on the original sample, not a held-out test.

### Which decisions survive a budget change?

Run chain/choices.rb with the four input pairs. Maximize symbolic followers,
then minimize decisions. Enumerate local subsets and combine exact costs.
Tied alternatives add counts, intersect mandatory decisions and union
possible ones. Independent products multiply counts and union the masks.
The masks concern review choices only. They establish no Ruby type.

The two-decision optimum is unique and required at every budget from two
through saturation. At ten, ten optimal sets share eight decisions, with
two more drawn from five possibilities. The earliest maximum of followers
minus decisions occurs at 42 decisions and 132 followers. This equal-unit
comparison is a diagnostic, not an assumed review price. The unique set
contains 22 method results, 14 parameters and six fields. Every minimum-cost
maximizer from 42 through 247 retains all 42. At saturation the unique
247 comprise 138 results, 91 parameters and 18 fields. Counts concern
conditional symbolic coverage on these inputs only.

### Withhold one premise category at a time

Run chain/premise_sweep.rb on the four input pairs. Block the entire
equation if any input needs the withheld premise. Recompute alternative
proofs and baselines from scratch. A blocked slot can still be reviewed
directly. Baseline slots may become followers, so compare within a row.
Categories are global stress tests, not probabilities or unit-cost fixes.

| Withheld | Decision-free | Original 42 | Reoptimized up to 42 | Original decisions mandatory after change |
| --- | ---: | ---: | ---: | ---: |
| None | 211 | 132 | 132 | 42 |
| Lexical self | 0 | 18 | 21 | 4 |
| Dispatch | 187 | 27 | 61 | 6 |
| All calls | 195 | 60 | 77 | 23 |
| Body identity | 68 | 81 | 97 | 19 |
| All stores | 156 | 91 | 96 | 29 |
| Field identity or after initialization individually | 156 | 86 | 94 | 26 |
| Closed instances or lookup completeness individually | 211 | 113 | 113 | 39 |
| Constant identity or ordinary construction individually | 202 | 124 | 126 | 40 |
| Initialized or receiver ancestry individually | 211 | 104 | 106 | 39 |
| All categories | 0 | 0 | 0 | 0 |

The largest recoverable loss is 34 under uncertain dispatch. Removing
lexical self has the lowest ceiling, reached with just seven decisions.
All these counts are symbolic, conditional on the remaining assumptions.

### Choose once before knowing which premise fails

Run chain/hedging.rb on the same inputs. At budget 42 use the nominal
model and each of 13 single-category omissions. Regret counts followers
lost relative to a fresh optimum in the same scenario. Baselines cancel.
Merge dependency components across scenarios. Optimize each weighted
sum by exhaustive local choices and exact budget convolution. Reweight
toward the worst scenario, then exchange choices within two components.
Search need not converge in general. A matching lower bound and replayed
witness certify this instance.

On the recorded input order the nominal, missing-after-initialization
and missing-dispatch scenarios admit weights 1, 3 and 7. Other weights
are zero. Their weighted separate maxima sum to 841, while a common
set scores at most 618. Thus some integer loss is at least ceil(223/11)
= 21. These weights certify a bound and have no probabilistic meaning.
One common set retains 28 original decisions, reaches 119 instead of
132 nominally and 40 instead of 27 without dispatch. Its largest loss
over all 14 scenarios is 21 versus 34 originally. This policy sacrifices
nominal reach. It does not address simultaneous missing categories,
nor does it establish that any proposed type is safe.

### Value of one advance check

Run chain/information.rb on the four pairs. Assume at most one withheld
category, a perfectly informative check on one category and no charge
against the 42 decisions. If absent, the scenario is known and regret
can be zero. Otherwise use a common set across the remaining scenarios.
Every pair of remaining scenarios gives a lower bound by averaging
their two losses. Evaluate all pairs and retain the strongest bound
for each check.

Only dispatch gives a bound below 19. Checking dispatch yields a lower
bound of 16, attained by a common set with 126 nominal followers on
the recorded input order. If dispatch is absent, choose the separate
61-follower optimum. Thus this check uniquely minimizes worst regret
in this experiment, reducing it from 21 to 16. A global dispatch check
may itself require many reviews. No such check has been implemented.

### Charge the advance check against the same 42 units

Run chain/check_cost.rb on the same inputs. Compare followers against
the original full-budget scenario optima, keeping the comparator fixed
while reducing the available decisions in both branches. Equal weights
on missing all-calls and missing body-identity give a lower bound in
the dispatch-available branch. Include the dispatch-absent branch at
its own reduced-budget optimum. The script reports fee, lower bound,
witness upper bound, absent-branch loss and present-branch decisions.

For fees zero through six the two bounds coincide at 16 plus the fee.
A perfect check strictly improves on regret 21 through four units, ties
at five and loses from six onward by nested feasibility. At higher
fees the bounds can diverge. This prices information only in hypothetical
review units. It neither verifies dispatch nor estimates its actual cost.

### Joint budget for type decisions and local dispatch reviews

Run chain/local_cost.rb on the four input pairs. Hold the 211 conditional
baseline expressions fixed. Charge one unit per additional equation
requiring dispatch, independent of call count. A successful check covers
all incoming calls in that equation and is shared across its descendants.
A whole-slot decision bypasses that equation. Keep the two kinds of
review distinct. This is a unit-cost scenario, not a measured effort.

Add a separate Boolean prerequisite per charged equation. Use these
prerequisites only for optimization. Independently replay each selected
set by blocking unchecked equations, so no check becomes a type tag.
All 491 budgets matched. The two-decision gain falls from 27 to 17.
At 42 units the maximum is 63 versus 132 with free dispatch. Across
minimum-cost maximizers the number of checks ranges from 2 to 13.
Reaching 132 first takes 123 units. At 393 units the maximum is 277
with 203 to 205 checks. Saturation needs 247 decisions and 243 checks
to reach all 317 followers. Neither baseline validation nor other
premise categories are included in these costs.

### Share dispatch review by callee

Run chain/shared_cost.rb with the four pairs. Repeat with --separate
before the pairs. Charge one review per app and lexical callee, keeping
singleton and instance methods distinct. Passing one call's result to
another may need both callees. Assume a successful review covers every
relevant dispatch to that body. A lexical match alone cannot prove this.
The control charges each equation-callee pair independently.

Across 243 equations the 274 pairs use 231 distinct callees. Of these,
195 occur once, 33 twice, two three times and one seven times. At full
coverage sharing saves 43 units against separate pairs and 12 against
the earlier one-check-per-equation model. Replay matched at every budget.

| Units | Separate pairs | Per equation | Shared by callee |
| ---: | ---: | ---: | ---: |
| 2 | 17 | 17 | 17 |
| 10 | 31 | 31 | 36 |
| 42 | 63 | 63 | 69 |
| 100 | 115 | 115 | 126 |
| 393 | 275 | 277 | 292 |
| First budget reaching 132 | 123 | 123 | 107 |
| First budget reaching 317 | 521 | 490 | 478 |

The first five rows count conditional followers. The last two count
units. Reviews of previously derived baseline slots remain outside this
budget, with no credit for reuse of their premises.

### Reoptimize as the existing equation set grows

Run chain/stages.rb with the same four pairs. Compare the original
equations with the existing Combination rules and Binding model, then
add Exits for explicit returns and rescue. Reuse the same pass candidates
and ancestor procedure. Check slot identity before solving. Replay each
budget witness from scratch. Old choices retain the original list without
reassigning redundant decisions. Common counts compare two witnesses,
so they cannot establish necessity.

| Model | Conditional baseline | At 42 with old choices | At 42 reoptimized | First saturation budget | Followers at saturation |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original | 211 | 132 | 132 | 247 | 317 |
| Combination and Binding | 325 | 136 | 138 | 299 | 382 |
| Plus Exits | 342 | 138 | 144 | 313 | 407 |

All stages preserve the leading two-decision score of 27. At 247 the
last model yields 324 with the old choices and 365 after reoptimization.
At 393, positive greedy reaches 360 versus 407 optimal. One saturated
witness has 342 transfer results and 65 mixed unions. For 3,934 slots
the conditional baseline still lacks 1,625 and followers lack 1,167
against the rounded 50/40 percent goals. These are decision budgets
with premise review excluded. Extra assumptions include normal results
of conversions, argument binding, post-state and exit coverage.

### External result contracts as decisions

Run chain/external_inputs.rb with four pairs. Match stopped external
calls against the first method in the cached lookup chain. Require
the recorded method name to agree. Leave 110 missing, 81 opaque, 17
without chains and 11 renamed calls blocked. The other 829 edges
(749 gem, 48 application and 32 other) may consume a new symbolic
decision. No external types or observed values enter the search.

One decision must cover every normal return across all relevant uses
of an owner, singleton flag and method name in a single application.
The second run splits by syntactic argument count as a sensitivity test.
Neither grouping verifies contract existence, precision, constant
identity, lookup completeness or dispatch. One contract may cost more
than a single slot review. Count input decisions outside the denominator.

| Budget | No external inputs | Per method | Split by argument count |
| ---: | ---: | ---: | ---: |
| 1 | 9 | 58 | 48 |
| 2 | 27 | 107 | 91 |
| 10 | 70 | 265 | 218 |
| 42 | 144 | 459 | 420 |
| 393 | 407 | 910 | 895 |

The baseline stays 342 out of 3,934. At 393 one per-method optimum
uses 162 external and 231 slot decisions. It is 664 followers short
of 1,574. Positive greedy reaches 881. Saturation at 963 followers
costs 476 units, or 492 when split. All counts include existing slots
and discarded results. They are not estimates of new annotations.

### Audit existing signature status after selection

Run chain/placement.rb with the same pairs. Generate the graph without
signature labels. Optimize total followers, breaking ties by minimum
cost. Carry the minimum and maximum untyped count across those ties.
Statuses are from the frozen inventory, never type evidence. Of 3,934
slots, 1,330 are untyped and 30 absent. The baseline covers 39 untyped.

| Budget | Without external contracts, total | Untyped range | With contracts, total | Untyped range |
| ---: | ---: | ---: | ---: | ---: |
| 2 | 27 | 9 | 107 | 2 |
| 42 | 144 | 37–59 | 459 | 47 |
| 393 | 407 | 160 | 910 | 187–216 |

With contracts the leading two choices cover 89 typed, 16 void and two
untyped results. At saturation the 963 include 491 typed, 154 void,
90 interface, 226 untyped and two absent. These labels describe potential
placement. No new signature has been verified. Maximizing total reach
alone can sacrifice opportunities on untyped slots.

### Favor parameters and fields without using existing type labels

Run chain/priorities.rb on the four pairs, optionally with --individual
before the pairs. The score uses only the kind of follower. Audit the
minimum and maximum untyped reach among sets tied on weighted gain,
total gain and then minimum cost. The weight order is results, parameters
and fields. A radix above the number of targets implements tie breaks.

| Budget | Uniform total / untyped | Weights 1,4,4 | Prefer parameters and fields only on total ties |
| ---: | ---: | ---: | ---: |
| 2 | 107 / 2 | 27 / 9 | 107 / 2 |
| 10 | 265 / 14 | 235 / 21 | 265 / 14 |
| 42 | 459 / 47 | 422 / 39–52 | 459 / 47 |
| 100 | 589 / 60–99 | 568 / 85–92 | 589 / 83–85 |
| 247 | 764 / 109–216 | 748 / 159–173 | 764 / 161–171 |
| 393 | 910 / 187–216 | 900 / 180–221 | 910 / 187–216 |

At two decisions, quadruple weights increase untyped reach in three
individual inputs and tie in one. At ten percent of each input's slots
the lower endpoint falls in two inputs. The aggregate gain at small
budgets does not justify a fixed weight across budgets. Tie breaking
preserves total reach by construction but can exclude a higher untyped
outcome. These are retrospective comparisons on the same four inputs.

### How much is beyond decision selection?

Run chain/remainder.rb with the same inputs. Among 1,330 untyped slots,
39 have decision-free expressions and 226 have nontrivial supports.
The remaining 1,065 consist of 494 results, 409 parameters and 162
fields. Receiver-only stops account for 365, parameter shape for 122,
no visible call for 104, complex calls for 94 and local binding for 93.

Across all slots, 2,629 have no nontrivial support or baseline proof.
Group each by its complete set of recorded stops. Enumerate all subsets
of 17 categories. Optimistically grant every row whose recorded stops
are covered, ignoring producer cost, type agreement and any other gaps.
Count bridges, self cycles and residual upstream gaps separately. Choose
categories by total reach alone and inspect untyped coverage afterward.

| Categories | Optimistic extra slots | Untyped among them |
| ---: | ---: | ---: |
| 1 | 889 | 365 |
| 3 | 1,452 | 574 |
| 5 | 1,903 | 796 |
| 7 | 2,205 | 900 |
| 8 | 2,303 | 939 |

The rounded baseline and follower goals require 3,541 distinct slots.
Even granting 342 baseline and all 963 possible followers for free,
another 2,236 are needed. Seven categories miss by 31. Eight clear
this necessary threshold only in the relaxation. This is a bound on
category coverage in the current representation, not on the number of
implementation changes or the sufficiency of any rule.

### Decisions that make receiver expressions available

Run chain/receiver_budget.rb on the four pairs. Restrict to the 889
targets with only receiver stops. Require all blocked receivers for
each target, using the existing slot equations and supported local
substitutions. Exclude a target when directly selected. This measures
symbolic inputs for later dispatch checks, not resolved methods or
typed results. Other producers of the target may still be unknown.

Ten have decision-free receivers. Of the remainder, 727 have at least
one unmapped receiver, five lack a non-self proof and 147 are individually
reachable, including 71 untyped. One field makes four untyped targets
ready. At ten decisions the optimum is 23 versus 22 greedy. At 42 it
is 59 versus 56, with 15 to 43 untyped across optima. The maximum joint
gain is 139 at 125 decisions because selected targets cannot also earn
credit. Independent replay matched each of the 126 budget witnesses.

### Reuse contracts on immediate inner calls

Run chain/inner_contracts.rb on the same pairs. For an otherwise
unmapped receiver inspect only the immediately nested call. Require
a lexical destination and a matching method name on the first cached
owner. Exclude safe navigation, blocks, attribute writes, initializers
and local definitions. Sharing is within an application and assumes
one contract covers all relevant returns, including the nested uses.
Nineteen existing contract candidates occur on 51 inner edges and
88 additional candidates on 209. A contract still costs a decision.

| Eligible inner contracts | Individual targets | At 10 | At 42 | Maximum joint gain |
| --- | ---: | ---: | ---: | ---: |
| None | 147 | 23 | 59 | 139 |
| Existing | 192 | 39 | 83 | 179 |
| Existing and additional | 368 | 91 | 167 | 352 |

Of 889 targets, ten remain decision-free, five blocked and 506 unmapped
in the last model. At 42 decisions the untyped range is 45 to 57.
The best singleton reaches 19, all outside the untyped set. These are
receiver prerequisites only. Do not add these counts to type coverage.

### Receiver readiness at unchanged type reach

Run chain/joint_readiness.rb with the four pairs. First maximize the
conditional type follower count, then minimize decisions. Compute the
range of additional receiver-ready targets among those tied plans.
These are disjoint populations. Condition on a high-frequency decision
in larger components, then solve independent residual scopes separately.
Include target identities in scopes to prevent credit for manual choices.

| Budget | Type followers | Additional receivers ready |
| ---: | ---: | ---: |
| 2 | 107 | 0 |
| 10 | 265 | 5 |
| 42 | 459 | 26 |
| 100 | 589 | 26–44 |
| 247 | 764 | 41–61 |
| 393 | 910 | 41–61 |
| 476 | 963 | 55 |

Fix the shared witness selection on flat stretches to reuse the cheapest
earlier plan at equal gain. Previously a score could be correct while
a representative spent extra decisions. Check the corrected cost and
receiver range against a primary-only witness for every budget.

### Free outer results once receivers are available

Run chain/receiver_ceiling.rb on the same four pairs. Optimistically
grant the outer result for each mapped receiver in the 889 receiver-only
targets, retaining all other inputs. Recompute least closure, including
downstream paths. A dependency is an availability condition only.
No receiver type is copied to the call result. Independently replay
representative budgets on the original graph and compare target sets.

| Budget | Prior followers | Free outer results | Direct receiver targets in one optimum |
| ---: | ---: | ---: | ---: |
| 2 | 107 | 107 | 0 |
| 10 | 265 | 293 | 36 |
| 42 | 459 | 542 | 106 |
| 100 | 589 | 731 | 177 |
| 247 | 764 | 974 | 248 |
| 393 | 910 | 1,120 | 297 |

The conditional baseline rises from 342 to 351. Of 1,332 individually
reachable locations, at most 1,331 can be followers together, first at
639 decisions. The 393-budget witness spends 206 on external contracts
and 187 on slots. Even this relaxation misses the 1,574 target by 454
at budget 393 and by 243 at saturation. It only relaxes mapped calls.
The counts do not establish any new result type.

### How far can shared receiver roots take the model?

Run chain/receiver_roots.rb with the four pairs. Trace ordinary receiver
sends and supported local substitutions to a mapped slot or external
contract. Stop at blocks, safe navigation and attribute writes. Ignore
all intermediate result costs, preserving other producers of the target.
This is a relaxation for choosing research priorities only.

| Extra receiver hops | Baseline | Followers at 393 | Maximum joint followers |
| ---: | ---: | ---: | ---: |
| 0 | 351 | 1,120 | 1,331 |
| 1 | 357 | 1,237 | 1,482 |
| 2 | 357 | 1,298 | 1,554 |
| Unbounded | 357 | 1,326 | 1,585 |

Of the 889 targets, 383 have mapped roots at depth zero, 169 more at
one, 79 more at two and 37 deeper. This leaves 221 unmapped. The
unbounded model misses 40% by 248 followers at the 393-unit budget.
Independent closure gives 1,573 at 649 and 1,574 at 650, the first
budget reaching the rounded goal. The latter witness includes 329
external contracts and 321 slot decisions. Its 357 baseline locations
remain 1,610 short of 50%. No intermediate result contract is verified.

### External contracts supplied before the review budget

Run chain/prepaid.rb with the four input pairs. Retain the free receiver
chain relaxation. Optimize the prepaid set for baseline reach, then
optimize additional followers with up to 393 decisions. Recompute both
closures independently. The total excludes manually supplied slots.
Movement into the baseline is not additional coverage.

| Prepaid | Conditional baseline | Followers | Total |
| ---: | ---: | ---: | ---: |
| 0 | 357 | 1,326 | 1,683 |
| 10 | 684 | 1,009 | 1,693 |
| 42 | 960 | 765 | 1,725 |
| 100 | 1,135 | 648 | 1,783 |
| 334 | 1,401 | 541 | 1,942 |
| 364 | 1,401 | 541 | 1,942 |

The first 334 suffice for the maximum conditional baseline. Full combined
coverage requires at least 285 prepaid inputs. Otherwise their union with
the remaining decisions would cost less than 678, the minimum cost of
1,585 followers before prepayment. A 285-input subset of a saturating
plan reaches 1,942 with 57 further external contracts and 336 slots.
This witness need not maximize baseline reach. Even all 364 prepaid
contracts leave the baseline 566 short of 1,967. The joint ceiling
misses 3,541 by 1,599. These are modeled contracts, not verified facts.

### Cross-application gem contract reuse

Run chain/shared_gems.rb with the four source/cache pairs and their
existing sibling gems directories. Only consider matches on owner,
method, singleton status, relative path under the gem store, definition
line and full source file SHA-256. The second scenario ignores the Ruby
version directory only. Code identity cannot verify uniform return
coverage across applications. Both scenarios assume it for costing,
retain app-local slots and keep the free intermediate result relaxation.

Of 364 contracts, 300 map to cached gem files. Strict matching has 18
pairs and one triple. Ignoring the version directory gives 37 pairs and
one triple. Expand every selected shared input to the original contracts
before replaying the reported witnesses.

| Model | At 10 | At 42 | At 393 | Minimum for 1,574 |
| --- | ---: | ---: | ---: | ---: |
| App-local | 348 | 653 | 1,326 | 650 |
| Matching gem paths | 399 | 688 | 1,343 | 633 |
| Ignore version directory | 453 | 728 | 1,360 | 616 |

Matching paths saves 17 decisions at the target. Even ignoring the
version directory leaves a gap of 223 decisions. The maximum remains
1,585. This experiment changes prices only, without supplying new types.

### Structural minimum for covering the entire population

Run chain/input_cut.rb with the four pairs. Supply all 364 external
contracts and grant intermediate receiver results as before. Inline
non-population helpers. Missing producer rows remain blocked. Require
every original non-initializer slot, including the 11 previously used
only as bridges. This is a completeness calculation, with no claim of
type agreement.

Of 3,934 slots, 1,977 require a whole-slot decision because at least
one producer is unavailable (883 results, 857 parameters, 237 fields).
After these inputs are given, four self cycles and one two-slot cycle
force at least five more decisions. Replaying a cut of 1,982 on the
original equations covers the population. Thus the lower and upper
bounds coincide. A budget of 393 needs a reduction of 1,589 decisions.
Even resolving every remaining cycle saves only five.

For comparison, excluding the 11 bridge slots from both choices and
targets yields 3,923 slots and a minimum of 1,981 decisions, leaving
1,942 non-manual results as before. Including them raises that count
to 1,952. The two conventions should not be mixed.

### Which stop categories must change?

Run chain/category_cut.rb on the same inputs. This sensitivity analysis
holds all external contracts and receiver assumptions fixed. Replace a
granted stop with a free producer, preserving every other input. For
each row collect its required category mask. Charge one decision for
every unresolved row plus one for each cycle whose members are all
released. Check that each cyclic component is a simple cycle. Compute
baseline masks by transitive union on acyclic rows. Sum subset counts
and replay extremal cases by direct closure.

Across all 65,536 subsets of 16 categories, seven grants still require
at least 447 decisions. Six eight-category sets fit 393. All six include
complex calls, external calls, local binding, no visible call, parameter
shape and receiver. The best eight-category set needs 349 decisions,
including seven cycle cuts. Its conditional baseline is 3,453 with 132
followers. Those six categories are necessary only at minimum cardinality.

Across all 1,502 budget-feasible sets, followers at minimum complete
cost range from 10 to 260. Across every subset the maximum is 559.
Granting producers for free mainly shifts work into the baseline.
It cannot demonstrate a 40% cascade in this model. Real fixes may
introduce new dependencies, which this relaxation deliberately omits.

### Can existing expression inputs eliminate direct decisions?

Run chain/occurrence_cut.rb on the four pairs. Use the all-slot projection,
prepaid external contracts and free receiver chain results. For each
remaining blocked producer, inspect the recorded expression occurrences
of original slots. Exclude the target itself. Release a row only if every
stop has at least one eligible occurrence. Keep existing nonblocked
dependencies. The strict experiment requires every eligible input. The
optimistic comparison grants just the released stops for free. Neither
assumes that an actual Ruby return type equals the type of a subexpression.

| Eligible occurrences, cumulative | Baseline | Minimum decisions | Followers |
| --- | ---: | ---: | ---: |
| None | 1,401 | 1,982 | 551 |
| Root | 1,403 | 1,932 | 599 |
| Receiver | 1,406 | 1,889 | 639 |
| Argument | 1,420 | 1,831 | 683 |
| All recorded roles including nested and aliases | 1,516 | 1,446 | 972 |

The optimistic lower bound equals the strict replay cost at each stage.
Among 1,977 initially forced slots, 536 have eligible occurrences at
every stop. This leaves 1,441 forced and five cycle decisions. Even the
broadest model needs 1,053 fewer decisions to fit 393. The scan is
limited to recorded expression leaves and available binding events.
Missing occurrences are not evidence that no semantic input exists.

### Optimizing the occurrence relaxation

Run chain/residual.rb with --stages before the pairs. Conditioning on
a decision deletes impossible proof alternatives and removes paid
inputs from the residual sets. Drop a directly selected target. Split
the remaining dependencies again and combine independent budgets.
The largest original component has 70 decisions. Thirty synthetic
systems match exhaustive enumeration. For every budget through first
saturation, replay a witness on the projected equations.

| Eligible roles | Baseline | At 42 | At 393 | Saturation cost | Maximum |
| --- | ---: | ---: | ---: | ---: | ---: |
| None | 1,401 | 216 | 551 | 336 | 551 |
| Root | 1,403 | 222 | 599 | 372 | 599 |
| Plus receiver | 1,406 | 234 | 639 | 390 | 639 |
| Plus argument | 1,420 | 238 | 669 | 424 | 683 |
| All | 1,516 | 332 | 842 | 590 | 972 |

At 393 the all-role model reaches 842 versus 827 for positive greedy.
A witness uses 54 fields, 77 results and 262 parameters. With prepaid
external contracts, free receiver chain results and assumed dependencies
on nested occurrences, a single field reaches 63. These are structural
opportunities only. The minimum 590 to maximize followers differs from
the 1,446 required for complete coverage including manual inputs.

### Unpack the strongest field under paid external contracts

Run chain/anchor_cost.rb on the same pairs. Choose the best singleton
in the all-role prepaid relaxation. Hold this field fixed and optimize
its marginal reach for each external budget. Subtract everything the
contracts alone already cover. Exclude the 11 bridge slots from scoring.
Each witness is replayed with and without the field.

Of the 63 candidates, nine are bridges. Without assumed occurrence
dependencies the other 54 fall to 46. The field by itself contributes
zero. With free intermediate results and one external contract its
marginal gain is 40. With two, three and four contracts it reaches
42, 44 and 45. Seven are necessary for all 46. With the occurrence
relaxation one contract yields 46 and eleven yield 54. Without free
receiver results the field contributes zero even with all external
contracts. Thus the single-slot headline hides additional costs.

### Charge each intermediate result in the 40-target example

Run chain/path_price.rb with the four pairs. Rediscover the field and
its best external partner. Keep both fixed and require a separate review
for each ordinary send in each receiver path. The sharing scenario
groups identical message prefixes from the same root within one app.
It assumes a review can establish one contract across the corresponding
arguments and contexts. A matching prefix alone cannot establish that.

Incremental gains over the external partner alone are zero at zero
reviews, 27 at one, 28 at two, 31 at five and 38 at 23. Full gain of
40 requires 34 reviews separately or 32 with sharing, hence 36 or 34
units including the pair. Replay with and without the field matches
every budget. The first 27 are exactly the earlier two-slot optimum
in the same input, not 27 additional locations. These costs constrain
the plan to the original pair and result reviews.

### Free choice upstream of the 40 followers

Run upstream.rb with the same four root/project pairs as path_price.rb.
Exclude direct decisions at these targets. Each has two minimal proofs.
Taking unions across targets and discarding supersets leaves two complete
plans costing 35 and 36. The cheaper one uses exactly the original two
writer slots (27 followers) plus 33 mandatory send reviews. Sharing by
root and message prefix gives 33 and 34, with 31 mandatory reviews.
Only one writer is mandatory across plans. The former external partner
is optional. Exact budget witnesses and single deletions from complete
plans replay on the unprojected graph. Review tokens model assumed
contracts. Equal message prefixes need not imply equal result types.

### Charging every receiver step across the four applications

Run paid_curve.rb with the path_price.rb pairs. Stdout is aggregate CSV
through saturation. Greedy stops on zero immediate return. Stderr shows
one witness composition per checkpoint with independent closure replay.
The 3,934 slots include 342 free outcomes. At budget 393 the results are

| Review unit | Optimal followers | Greedy | Slots / external / reviews | First 1,574 | First 1,600 |
| --- | ---: | ---: | --- | ---: | ---: |
| Per step per request | 918 | 883 | 166 / 151 / 76 | 1677 | 1858 |
| Shared root and prefix within app | 1019 | 928 | 127 / 151 / 115 | 1386 | 1539 |

Even the shared scenario falls 555 followers short at budget. Free plus
followers saturates at 1,942, still 25 below 1,967. Direct choices are
excluded. The review units are hypothetical and carry no type evidence.

### Independent one-decision components

Run unit_components.rb with the four path_price.rb pairs. With receiver
reviews free, 328 components each spend one input to earn one follower
(144 external, 97 parameter, 69 method result and 18 field inputs).
Separate these components and convolve their linear return with the
remaining frontier. Every budget agrees with the unsplit solver.
At 393 decisions all optima spend 90 to 149 on these units. At 650,
the first budget reaching 1,574, every optimum spends all 328.
The net increase of 248 thus comprises 179 to 238 independent outcomes
and 10 to 69 elsewhere. The two solutions need not be nested. Of 257
budget increments, 248 gain one and nine gain zero. Independence here
is relative to the recorded proof alternatives.

If the only change permitted is grouping independent units, an optimistic
width w can yield at most min(w*j, 328) from j decisions. Packing full
groups first attains this upper bound in the abstract model. At 393 total
decisions widths 1 through 6 yield 1326, 1481, 1544, 1568, 1576 and
1582 followers. Width four still misses by six. A single group covering
all 144 external units with everything else unchanged yields only 1469.
Any partition reaching 1574 must save at least 650 - 393 = 257 decisions
when expanded back into units, so at most 71 groups can remain including
singletons. No grouping is asserted to be valid for real contracts.

### Can decisions stay within connected components?

Run component_price.rb on the same pairs. Keep paid reviews, recomputing
components separately for each price model. Limit zero selects only
one-input one-output components. Positive limits select all components
with at most that many candidate inputs. Give each selected component
its own maximum for one decision, or pool all selected maxima for one
decision. Unselected components retain their exact cost curves. Expanded
witnesses replay at the endpoints and around the pooled threshold.

| Price | Pooled units at 393 | First pooled limit reaching 1574 | One per component at 393 | Components |
| --- | ---: | ---: | ---: | ---: |
| Individual | 1105 | 16 | 1431 | 562 |
| Shared | 1209 | 8 | 1433 | 560 |

Each component contributes at least one to the sum of maxima, 1600.
Missing at most 26 therefore requires touching at least 536 or 534
components. Even perfect within-component compression needs another
143 or 141 component visits beyond one per decision. These bounds apply
to bundling existing inputs only. Introducing new proofs or changing
the zero-cost baseline changes the problem.

### Which inputs must become cheaper?

Run kind_price.rb with the four pairs. Charge one for each selected
input of a listed kind and zero otherwise. Free inputs remain optional
because directly choosing a slot forfeits its follower credit. The
baseline stays fixed at 342 throughout. These are optimistic bounds on
the same 1,574 followers, including those obtainable at zero price.

| Charged inputs | Individual minimum | Shared minimum | Individual at 393 | Shared at 393 |
| --- | ---: | ---: | ---: | ---: |
| Slot | 299 | 299 | 1600 | 1600 |
| External | 302 | 302 | 1600 | 1600 |
| Review | 1008 | 722 | 1329 | 1441 |
| Slot and external | 626 | 626 | 1341 | 1341 |
| Slot and review | 1344 | 1057 | 1117 | 1235 |
| External and review | 1340 | 1051 | 1164 | 1263 |
| All | 1677 | 1386 | 918 | 1019 |

Free reviews give 15 outcomes at zero price. Moving those 15 to the
baseline instead recovers the earlier 1,326 at 393 and 650 decisions
to reach 1,574 additional followers. Even with the more generous fixed
baseline, review costs and at least one other kind must fall. Minima in
different rows need not share a witness. Each row replays at zero, 393
and its first qualifying budget on the original graph.

### Keeping one input kind individually priced

Run bundle_width.rb with the same pairs. At width w, charge w units
for each fixed input and one for any other input, with 393*w units
available. This is equivalent to freely packing the other two kinds
together in groups of at most w. If all solutions need at least M
inputs and at least F fixed inputs, then M <= F + w*(393-F) is
necessary. Search from that lower bound and replay the resulting sets.

| Fixed kind | Individual minimum width | Shared minimum width |
| --- | ---: | ---: |
| Slot | 16 (1576) | 13 (1578) |
| External | 16 (1575) | 13 (1578) |

With shared reviews both width-12 optima reach 1572. The width-13
slot-fixed witness spends 303 on slots and 90 on packing 342 external
and 822 review inputs. Packing those two kinds separately would cost
91 for this witness. The external-fixed witness spends 307 on external
inputs and can fit 336 slots and 780 reviews in 26 and 60 groups even
without mixing kinds. These are abstract capacity bounds only.

### Separate input kinds and application boundaries

Run separate_packing.rb with the same four pairs. For each witness
round the two bundled counts up independently, then repeat within
each application. Replay expanded inputs on the original graph.
The mixed optimum one width lower rules out every narrower partition.

| Reviews | Individually charged | Width | Narrower upper | Decisions for 1574 by kind | By kind and app |
| --- | --- | ---: | ---: | ---: | ---: |
| Individual | Slot | 16 | 1570 | 392 | 393 |
| Individual | External | 16 | 1570 | 393 | 394 |
| Shared | Slot | 13 | 1572 | 389 | 391 |
| Shared | External | 13 | 1572 | 389 | 392 |

These are witness costs, not necessarily minima. Widths are tight for
kind-only grouping. With application boundaries the 394 witness leaves
one case open at budget 393. The 389 shared slot-fixed example uses
299 slots, 342 external inputs and 811 reviews. It reaches four fewer
followers than the earlier 394 example. Grouping within a kind still
assumes arbitrary packing and says nothing about contract validity.

### Exact per-application rounding

Run rounded_price.rb on the same four input pairs. Within one application,
a fixed input costs w and the other inputs cost 1. For each gain retain
the least total weight C for each review count modulo w (remainder r).
The separate bill is ceil((C-r)/w) plus one if r is positive. This
remains ordered under all common extensions with the same starting
remainder. Round before combining applications. Discard states more
than 26 below their local maximum because replacing a local solution
with its maximum cannot hurt independent components. The recurrence
keeps direct choices out of follower credit. Tests compare against
all subsets on two synthetic applications.

Minimum costs over all gains at least 1574 resolve the open case.
Individual reviews with external inputs priced singly require 394
decisions at width 16 and 389 at width 17. With slots priced singly,
width 16 costs 392. Shared reviews at width 13 cost 391 with external
inputs priced singly and 390 with slots priced singly. Together with
the narrower mixed upper bounds, these certify all four minimum widths
under arbitrary packing within each application and input kind.

### Reuse across distinct targets

Run proof_reuse.rb with the four input pairs. Count each target once per
input, either intersecting or uniting its minimal proofs. Keep inputs
occurring at two or more targets. Restricting choices drops an entire
proof when any input is missing. In a second optimization allow all
inputs but make the retained ones optional at zero cost, keeping 342
baseline outcomes fixed. Replay both on the original graph.

| Reviews | Reuse criterion | Eligible | Only eligible at 393 | Only eligible maximum | Eligible free at 393 | Other inputs needed for 1574 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Individual | Every proof | 183 | 548 | 548 | 1043 | 1496 |
| Individual | Any proof | 571 | 848 | 861 | 1248 | 1191 |
| Shared | Every proof | 316 | 794 | 794 | 1263 | 1078 |
| Shared | Any proof | 639 | 995 | 1045 | 1394 | 833 |

Thus even perfect reuse of all already repeated inputs leaves a floor
of 833 one-target inputs under the shared pricing model. A repeated
input may still be used only once in a particular selection. No new
contract or cross-target type equality is inferred.

### Which decisions work only together?

Run joint_gain.rb with the four input pairs. For each closed set of at
least two inputs appearing at two or more distinct targets, report
size, possible support, mandatory support, total followers and joint
followers. A joint follower disappears under every single deletion.
This is equivalent to equality with a minimal proof. Every proof is a
closed intent in the proof context, so tallying exact sets independently
checks completeness for all repeated joint gains.

Individual and shared pricing yield 230 and 305 frequent multi-input
intents. Only 95 and 142 have two or more joint followers. With shared
pricing the most frequent pair appears at 55 targets but reaches 11,
seven jointly. The best total among frequent multi-input intents is
106 from two external inputs, including 25 joint followers.

Under both prices the maximum joint gain is 27. The original two writer
inputs and an alternative triple (one slot, one external contract, one
review) attain it on precisely the same 27 targets. Both sets appear
in proofs for 46 targets and are mandatory as sets at zero. Filtering
on mandatory support would discard both. Expanded witnesses replay
on the source graph. These are conditional outcomes, not verified types.

### Ordering the remaining proofs

Run adaptive.rb with the same four pairs. After each batch subtract
the chosen inputs, discard supersets and rank each remaining proof by
net new followers per decision. Charge every input individually.
Break density ties in favor of shorter proofs. Update only the affected
component. Width limits apply to remaining proof size, not arbitrary
combinations. Compare every prefix including partial batches.

| Reviews | One at 393 | Two | Three | Unlimited | Exact | Unlimited final |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Individual | 883 | 913 | 914 | 914 | 918 | 1529 |
| Shared | 928 | 1006 | 1013 | 1014 | 1019 | 1543 |

Unlimited proof size keeps the maximum gap through 393 at 15 in both
models, but neither sequence reaches 1574. No prefix loses followers
on these runs. Breakpoints replay on the original graph.

### Preserving future followers

Run reserved_order.rb with the four pairs. Protect each target with at
least one proof using no potential follower as an input. There are 1594
such targets. Keep the adaptive prefix until its next decision would
exceed the allowed number of protected choices. Remove completed rows,
subtract chosen inputs, reject proofs using any further protected
choice, then resume adaptive selection.

Every remaining protected target still has a proof containing no target.
That proof earns positive gain while incomplete if taken as a whole,
since it cannot forfeit another target. If reduced to a smaller proof
by minimization the same property holds. The finite positive-batch
search must therefore cover all protected targets except those directly
chosen. This guarantees eventual coverage, with no fixed budget bound.

| Reviews | Allowed direct choices | At 393 | First 1574 | Final | Decisions |
| --- | ---: | ---: | ---: | ---: | ---: |
| Individual | 0 | 910 | 1680 | 1600 | 1858 |
| Individual | 20 | 916 | 1765 | 1580 | 1833 |
| Shared | 0 | 1011 | 1389 | 1600 | 1539 |
| Shared | 20 | 1014 | 1453 | 1580 | 1512 |

Without the cap the ordering directly chooses 71 or 57 protected
targets, exactly the observed shortfall from 1600. With zero allowance
both sequences reach 1574 three decisions after the exact optimum.
Choosing 20 improves the early budget but delays the threshold.
These remain conditional structural predictions.

### Exact curves without directly choosing protected targets

Run protected_hull.rb with the four pairs. Filter out proofs requiring
a protected choice. For each component find the upper concave hull of
its exact budget curve, checking that selected vertex witnesses nest.
Merge the successive differences by decreasing slope and use immediate
gain within each batch. Nesting is checked on these data only. At each
batch boundary a common slope supports the component choices, and the
combined gain is checked against the restricted optimum.

| Reviews | Restricted at 393 | Ordered at 393 | Restricted and ordered first 1574 | Optimal boundaries | Worst gap to restricted |
| --- | ---: | ---: | ---: | ---: | ---: |
| Individual | 910 | 909 | 1680 | 710 | 17 |
| Shared | 1012 | 1012 | 1387 | 693 | 15 |

The previous protected adaptive order already met the individual upper
bound at 393. The hull order saves two decisions at the shared threshold
but loses one follower at the individual budget. Both orders reach 1600.

### Can a prefix still reach 1600?

Run extendible.rb on the same pairs. There are 1601 potential followers.
Reaching 1600 rules out directly selecting two of them. For each zero
or one target choice, add all non-target inputs, which cannot reduce
credit. Exactly two resulting sets reach 1600 under each pricing model.
Every extendible prefix is contained in one of them, and any subset of
either can extend to 1600. This concerns final gain, without a deadline.

Optimize separately on each set and take the pointwise maximum. Across
all budgets the result equals the protected optimum, although this
does not certify that every protected prefix can extend. The first
conflict with unrestricted optimality is k=8 under both prices. Worst
deficits are 10 at 597 (individual) and 9 at 194 (shared). At 393 the
unavoidable deficits are 8 and 7. The earliest 1574 compatible with
eventual 1600 is 1680 or 1387 respectively. These are per-budget
bounds, not a claim of one jointly optimal ordering.

### Continuing a particular 393-decision optimum

Run continuation.rb with the four pairs. Freeze the unrestricted
solver's chosen optimum at 393. Subtract it from all proofs and retain
already earned targets that are still decision candidates in their own
component. Otherwise the suffix could take credit for a target it later
chooses directly. Replay the combined witnesses independently.

| Reviews | Gain at 393 | Direct targets | First 1574 | Maximum |
| --- | ---: | ---: | ---: | ---: |
| Individual | 918 | 22 | 1752 | 1579 |
| Shared | 1019 | 15 | 1415 | 1586 |

Both prefix optima admit a continuation to the 40% goal. The extra 75
and 29 decisions versus unrestricted thresholds apply to these fixed
prefixes. Other tied prefixes may have cheaper continuations.

### Preserve the most future followers among tied optima

Run direct_tie.rb with the four pairs. Among maximum-gain selections
at each budget minimize the number of directly chosen potential
followers. Union bit masks across residual subproblems so that common
branch choices count once. Check every primary optimum against the
original solver. With 1601 candidate targets, a prefix directly choosing
d of them has an eventual ceiling of 1601 minus d.

| Reviews | Gain at 393 | Minimum direct | Eventual maximum | First 1574 for this prefix |
| --- | ---: | ---: | ---: | ---: |
| Individual | 918 | 8 | 1593 | 1698 |
| Shared | 1019 | 7 | 1594 | 1397 |

Both continuations attain their ceilings. These maxima are exact across
all first-stage optima. Time to 1574 improves by 54 and 18 decisions
over the original witnesses. The deadlines are specific to the selected
prefixes and may improve with other ties.

### Exact earliest 40% after any optimal 393-prefix

Run prefix_core.rb with the same pairs. Intersect and unite input
masks on tied maximum gains. The optimum strictly increases at 393,
so every optimum uses the full budget and no redundant choice can
occur. This measures common **decisions** across optimal selections.
It makes no claim about a type being common across solutions.

| Reviews | Mandatory inputs | External / slot / review | Possible inputs | Mandatory gain | Earliest 1574 |
| --- | ---: | --- | ---: | ---: | ---: |
| Individual | 142 | 77 / 55 / 10 | 560 | 661 | 1698 |
| Shared | 201 | 88 / 59 / 54 | 613 | 819 | 1397 |

Every continuation that keeps an optimal prefix must contain its
mandatory inputs. Freeze only these and solve the remaining problem
to bound the earliest threshold from below. Within a minimum-cost
threshold witness, optimize again at 393 using only its inputs.
Both restricted optima equal the unrestricted prefix gains, 918 and
1019. This certifies attainability and makes the extra 21 and 11
decisions unavoidable for a nested pair of optimal-prefix and
threshold selections. The direct-choice tie breaker also attained
both lower bounds on these data.

### Best early gain with a shortest 40% deadline

Run deadline.rb with the same four pairs. The first budget reaching
1574 hits it exactly, so all plans meeting that deadline maximize gain
there. Intersect and unite their decisions. A prefix from the intersection
can precede every such plan, while any prefix compatible with even one
plan must use only the union. Re-optimize on both sets at 393.

| Reviews | Deadline | Intersection | Union | Best at 393 | Loss vs unrestricted |
| --- | ---: | ---: | ---: | ---: | ---: |
| Individual | 1677 | 1641 | 1718 | 910 | 8 |
| Shared | 1386 | 1294 | 1426 | 1012 | 7 |

Both bounds coincide at 393. One early selection therefore achieves
the best deadline-compatible gain without committing to a particular
finish. This certifies nested sets at two budgets. It does not require
that the intermediate gains be optimal or even monotone.

For each budget from zero through 393 separately, optimizing on the
intersection matches optimizing on the union in both models. Comparing
one finish against the union through the deadline gives no open budgets
under individual pricing. Shared pricing leaves 664 budgets with a
gap of one or two followers between those bounds.

### Three views of the same decisions

Selection experiments end at the shortest-deadline comparison. Run
cohort_curve.rb with the four pairs to reproduce the external-input
curve. The exact choices and their tie order are frozen before reading
the audit labels. All columns count followers only. The second omits
only instance method results whose owner has ActionController::Metal
in its lookup chain and whose name is in that owner's reflected action
list. Parameters, private helpers and mailers stay. The third uses
product untyped status independently, so columns overlap.

On the original product snapshot, populations are 3934 / 3549 / 1330
and zero-decision outcomes 342 / 294 / 39. At 393 decisions the same
selection reaches 910 / 687 / 206. Of the 910, 223 are action returns.
The first decision alone reaches 58 / 5 / 1. External inputs cost 162
of 393 and do not enter any population. Product status is a comparison
only, never an input to a proof.

### Missing inputs and one-class sensitivity

Run link_gain.rb with the four pairs. This uses the input-cut topology
that defined the 1977 blocked targets. It counts all 11 bridge slots,
pre-supplies 364 external contracts and assumes intermediate send
results available given their root. It starts at 1401 automatic outcomes
and 551 followers at budget 393. Do not add gains to the 910 curve.

Each row below has only the indicated missing kind. The final row
needs multiple kinds. The trial retains all known dependencies and
adds every other visible candidate slot recorded in each blocked
expression, requiring at least one per missing producer. The last
column instead grants the missing producer outright with no new
dependency. Both are counterfactuals. A slot mentioned in an expression
need not determine its value. Zero means the current occurrence scan
gave no gain, not that another source cannot supply the missing link.

| Needed information | Results | Parameters | Fields | Extra followers | Extra automatic + followers | Grant total delta |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Block result, safe send or assignment value | 260 | 4 | 12 | 110 | 144 | 276 |
| Receiver and dispatched return | 168 | 32 | 21 | 59 | 77 | 220 |
| External method return contract | 150 | 6 | 10 | 57 | 81 | 166 |
| Reaching local definitions | 23 | 139 | 36 | 48 | 50 | 197 |
| Other expression operands and result | 71 | 19 | 2 | 30 | 32 | 92 |
| Container elements and shape | 40 | 7 | 25 | 23 | 30 | 72 |
| Actual argument value | 0 | 98 | 0 | 23 | 27 | 98 |
| Memoized old and assigned values | 43 | 0 | 0 | 17 | 17 | 43 |
| Normal and early exits | 23 | 0 | 0 | 16 | 18 | 23 |
| Constructor identity and result | 27 | 2 | 23 | 13 | 23 | 52 |
| Unseen call sites | 0 | 271 | 0 | 0 | 0 | 271 |
| Formal, default and rest binding | 0 | 243 | 0 | 0 | 0 | 243 |
| Compound stores | 0 | 0 | 68 | 0 | 0 | 68 |
| Missing or recursive helper | 12 | 1 | 15 | 0 | 0 | 28 |
| Argument expansion | 0 | 16 | 0 | 0 | 0 | 16 |
| Unseen writes | 0 | 0 | 2 | 0 | 0 | 2 |
| Multiple kinds | 66 | 19 | 23 | — | — | — |
| Total blocked | 883 | 857 | 237 | — | — | — |

The grant total includes moves from followers to automatic outcomes.
For instance unseen calls add 389 automatic outcomes but remove 118
followers. Each trial recomputes a label-blind selection and checks
closure. Changes are net differences and cannot be added across rows.

### Checking the value flow behind the leading call groups

Run call_links.rb with the four pairs. Split stops before repeating
the single-class experiment. Only shapes are classified. Method names
do not establish a dispatch target. At 393, the following changes in
followers use the original product snapshot, in the same three views.

| Shape | All | Without action returns | Untyped |
| --- | ---: | ---: | ---: |
| Other inline blocks | 36 | 35 | 16 |
| Chained receiver | 26 | 27 | 11 |
| Forwarded block | 26 | 26 | 4 |
| Format negotiation | 21 | 1 | 3 |
| Transaction or lock | 13 | 12 | 5 |
| Mapping | 12 | 12 | 10 |
| Filtering | 9 | 8 | 7 |
| Safe navigation | 7 | 7 | 6 |

These are net changes after reselecting inputs. A subset delta may
exceed the all-target delta. Key checks before admitting an edge are

* Follow a block result only if the resolved implementation returns it
  and all exits are covered. A normal array map collects the block
  results, while select keeps original elements. Mapping prices to
  strings and selecting prices by a string predicate yield different
  element types. A break with a symbol can replace either array.
* A transaction needs the resolved implementation and rollback path.
  A swallowed rollback can yield nil even with an integer at the end
  of the block. A forwarded block needs its actual callable and yields.
* Follow each send in a chain only after identifying the receiver,
  lookup and applicable return contract at every hop. An empty array's
  first element can be nil. A safe send skips only nil, never false.
* An action format block registers handlers. Its last expression need
  not be the negotiated response. A raise argument is not a normal
  return from the caller. An override that returns normally prevents
  treating a method named raise as an unconditional exit.
* For an external contract, require applicable arguments and complete
  normal outcomes. A collection argument to find may produce an array.
  A boolean-only contract omits possible nil for save, update and touch.

### Prepaying declared returns

Run signed_inputs.rb with the directory of the locked RBS 4.3.0
distribution followed by the four pairs. Use only its core and standard
library signatures and require a matching declaration cache member,
owner and singleton flag. All overloads must have concrete returns.
No generated application signature is read. Declaration validity and
actual dispatch remain distinct assumptions. This trial pays neither
when both are granted. It does not infer which overload applies.

Of 233 app-local contract inputs, 8 meet this condition, 180 others
have gem locations worth inspecting, and 45 remain unclassified by
this test. A gem location does not prove its body returns a known type.
This is not a scan of every optional third-party signature collection.

On the original snapshot, prepayment moves automatic outcomes from
342 to 353. At 393 decisions, followers change from 910 to 907
(684 excluding action returns and 209 product-untyped). Combined
coverage rises from 1252 to 1260. Against the separate 1967 automatic
and 1574 follower targets the deficits are 1614 and 667. Distinguish
the shift to zero cost from newly reachable outcomes.

### Require a specific value source

Run producer_links.rb with the same pairs. Use the input-cut fixture
and replace only identified edges. For a local read require a named
method formal in the same scope with no local write, no detected
reflective access and a unique definition. A default or keyword formal
is still a real producer even when its actual arguments are unknown.
The edge requires lexical binding and no hidden writes. Reassigning
price or changing it through binding.local_variable_set blocks it.
A block parameter shadowing a method parameter cannot stand in for it.

On the original snapshot the formal edge removes 47 blocked rows and
adds 2 automatic outcomes and 45 followers at 393 (45 without action
returns and 20 untyped). Conditional transaction tails, filter receivers
and map tails remove only 1, 3 and 1 blocked rows respectively. Combined
with the formal edge they reduce 1977 to 1925, adding 6 automatic and
46 conditional followers. A transaction requires accounting for nil on
rollback. A map result wraps the tail in an array and filter requires an
element upper bound, not identity. These edges measure availability only.

Run formal_transfer.rb to isolate just the formal edge in the original
external-input model. Automatic outcomes rise to 343. At 393, gains
are 924 / 701 / 210, up 14 / 14 / 4 on the original snapshot. Saturation
moves from 963 to 1009 followers. No call coverage or default value is
fabricated for the newly referenced parameters.

### Unseen callers

Run incoming_link.rb on the same pairs. Among 271 parameters with no
visible direct call, 119 have no same-name send in the scanned bodies,
51 lack a unique eligible definition, 42 fail the receiver or argument
shape checks, 47 lack usable argument sources, and 12 have a candidate.
Apply this trial alone. Require every candidate argument at its position.
At 393 the original snapshot gains 2 / 2 / 3 followers, plus one
automatic outcome. The total reaches 974 followers at saturation.

The candidate requires actual dispatch to this definition, coverage
of all callers, stable field identity and lexical binding. A payment
adapter can answer charge even when only one shop definition has that
name in the application. A call through send can supply another type.
No same-name match alone is safe for a product signature.

### Combined trials and overlap

Run joint_links.rb with the RBS directory and four pairs. In the
external-input model combine the conditional producer links, candidate
incoming arguments and eight prepaid signatures. On the original
snapshot direct-free counts are 355 / 307 / 40 and followers at 393
are 925 / 702 / 219. Compared with the original 910 these are net
gains of 15 / 15 / 13. Dispatch and call coverage remain assumptions.

Run link_overlap.rb with four pairs for a separate sensitivity test on
the input-cut model. When all expression mentions can act as producers,
the automatic count moves from 1401 to 1516 and followers from 551
to 842. The combined total adds 444 locations and loses 38, for a net
406. Seventeen former followers become automatic. Single-class trials
add 504 locations counting repeats, 502 distinct. Fifteen gains occur
only in the combined selection and 73 of the single-trial gains drop
out. Each selection is computed independently, so these set differences
include budget reallocations. They do not establish semantic dependence.
Even this combined trial misses the automatic target by 451 and the
follower target by 732.

### Pricing selected Rails responses at zero

Run response_inputs.rb with the four pairs. Limit the experiment to
implicit or explicit self in controller instances and exact recorded
gem owners. Check static status and keyword shapes, rejecting splats,
dynamic status, arbitrary body expressions and non-body renderers.
For each accepted occurrence assume both continued dispatch and an
applicable valid response contract. A call-shaped redirect argument
could itself return a hash overriding the status. Source identity,
argument applicability and normal return semantics remain premises.

In the original snapshot 235 redirects, 102 renders and 35 head calls
pass the screen. The automatic counts rise from 342 / 294 / 39 to
562 / 345 / 41. At 393 the follower counts drop from 910 / 687 / 206
to 695 / 638 / 205. The combined change is only +5 / +2 / +1.
Of the 220 additional automatic outcomes, 169 are action returns.
The original inputs already made those calls inexpensive as shared
contracts. Avoid counting a shift from paid to free twice.

### What is still missing after every occurrence is linked?

Run remaining_kinds.rb with the four pairs. The occurrence model
leaves 1441 forced targets and five more cycle decisions. Even
ignoring cycles, reaching 1967 automatic plus 1574 followers would
require releasing at least 1048 forced targets. Of 514 blocked only
on unseen calls or parameter binding, at least 121 must be released
even if everything outside those two groups becomes available.

As a separate optimistic test, grant entire remaining stop classes.
Among 65536 subsets, six classes still cost at least 411 decisions.
Sixteen seven-class subsets cost 330 to 393. Every one includes unseen
calls, parameter binding, reaching local definitions and receiver
resolution. This necessity holds only at minimum class count. Across
all 4812 budget-feasible subsets no single class is mandatory.

The best follower count at minimum complete cost among those subsets
is only 452 with 3091 automatic outcomes and 391 decisions. Free grants
can eliminate a missing input without creating a useful dependency.
The automatic and follower goals therefore require separate measurement.

### Paid coverage at 393 decisions

Use the individual PathPrice convention, including one decision per
receiver path step per request. Count base plus followers, excluding
direct choices. The target is 3541 of 3934. The old external-only curve
does not include those path opportunities or fees. No product type is
a premise. The aggregate paid_limits.csv audits the frozen graph against
four product runs at 8e505a710. Masks overlap and reflect the same
selection, with populations 3934 / 3549 / 1330. Only the first column
of each triple is optimized.

Run paid_limits.rb with the four source/project pairs. Each trial
replaces just the missing inputs in one class with free facts, retaining
ordinary dependencies, external prices and review gates. Multiple
denotes targets with mixed stops. This bounds additions confined to those
holes with the same other obligations. It cannot bound a rule that also
eliminates existing obligations. Neither the free facts nor the resulting
totals are accepted evidence. joint_limits.rb grants the four classes
together including mixed cases wholly inside the group. In omit rows
the named class is withheld, except together which grants all four.
Removing unseen calls, parameter binding, local definitions or receiver
resolution from 2073 loses 320, 254, 231 or 17 respectively.

The earlier occurrence relaxation leaves 1441 / 1390 / 591 blocked
roots and 964 / 926 / 436 further descendants (blocked_reach.rb).
Reverse reach counts overlap between causes. They do not predict gains.

Run incoming_limits.rb and absent_limits.rb to subdivide unseen calls.
Of 271 parameters, 119 lack a same-name call in indexed method bodies
(+140 ceiling), 51 have ambiguous ownership (+60), 47 lack value
sources (+54), 42 fail the call screen (+51), and 12 pass the screen
(+13). Of the 119, 74 have no same-name call or symbol in app Ruby
after separating constructors, perform and setter names (+84).
A template, callback or external caller may supply arguments. A
same-name call on another class or a symbol used as a key proves
nothing about dispatch. No unseen-call grant enters the measured score.

Run paid_formal.rb for the first measured addition. A depth-zero read
of an incoming formal in a unique definition can depend on that
parameter when no rebinding or screened reflective access occurs.
This assumes ordinary lexical scope and no hidden write. For example,
assigning nil to the local or changing it through binding invalidates
transfer. The parameter still needs a producer or a paid choice.
The structural score changes from 342 + 918 to 343 + 932. These are
conditional availability counts, not verified concrete signatures.
For updated ceilings pass PaidFormal.gather runs to PaidLimits.prepare,
then PaidLimits.trials and JointLimits.trials. A newly explicit dependency
remains charged even in a free-stop trial, so the updated joint ceiling
can fall. No RBS contract has been made free.

### Are missing callers in templates?

Run entry_limits.rb then view_limits.rb on the paid formal graph.
Of the 74 residual parameters, 55 have a view token (+63 ceiling),
one only a support token (+1) and 18 neither (+20). For 46 there
is a same-name ERB send with compatible syntax. Four have only
other calls and five no parsed call. The screen skips broken extracts
and never renders a template. A match in text or a call on an unrelated
object cannot justify passing an argument to this definition.

| Trial | All | Without action results | Product untyped |
| --- | ---: | ---: | ---: |
| Current | 1275 | 1003 | 255 |
| Grant all 46 | 1327 | 1055 | 275 |
| Free values and one check per app and message name | 1292 | 1020 | 256 |

The last row intentionally undercharges individual call checks by
sharing across occurrences, owners and parameters. It bounds this
screened subset if each new send requires an independent review and
no existing fees disappear. Even that ceiling adds only 17. Defer
this path. Neither optimistic trial changes the accepted score.

### Effect of a required call review on the ceiling

Run caller_checks.rb for the 152 unseen parameters with a same-name
call. Grant all argument values and charge only one check per app
and name or one per destination definition. The latter assumes
distinct destinations require separate confirmation. It still shares
a review across all callers and all parameters of a definition.

| Subset | Gain per name | Gain per definition |
| --- | ---: | ---: |
| All 152 | 68 | 52 |
| Ambiguous destination | 40 | 24 |
| Call syntax | 13 | 13 |
| Missing value | 9 | 9 |
| Simple candidate | 1 | 1 |

Run paid_calls.rb for free ceilings and block_checks.rb for a
minimum charge of one per target with a complex call. This applies
when resolving the call requires a new independent check. A static
proof requiring no decision is outside this bound.

| Subset | Free gain | With checks, total / without actions / untyped |
| --- | ---: | ---: |
| All 276 | 300 | 1300 / 998 / 257 |
| Other block | 102 | 1286 / 1012 / 256 |
| Format response | 52 | 1277 / 975 / 242 |
| Forwarded block | 41 | 1275 / 1002 / 253 |

Remaining free gains are transaction 37, safe send 29, map 17,
filter 11 and view helper 10. Even the full paid trial gains only
25. Subsets can decline because the all-target witness changes.
No call identity follows from this trial. A method with the same
name may return a different value or never invoke the block.

### Parameter binding after direct reads

Run formal_limits.rb and indirect_formals.rb with the same pairs.
Among 243 blocked parameters, rest (16), keyword rest (12) and block
(5) have a syntactic packaging constraint. Even granting complete
types for these 33 adds only 33. An array wrapper alone does not
identify the element type. Nineteen others fail an indexed call
shape (+21). No fully matched direct call remains at this barrier.

For the remaining 191 (+225), search all indexed bodies by spelling,
including new for instance initialization. Use Binding.match to check
argument layout. This deliberately overcounts unrelated constructors.
The table gives total gains when resolving each group in isolation.

| Candidate | Parameters | Free gain | One review per definition |
| --- | ---: | ---: | ---: |
| Possible explicit actual | 78 | 101 | 63 |
| Only defaults among matches | 18 | 20 | |
| No same-name call | 82 | 88 | 40 |
| Incompatible syntax | 13 | 15 | |

Granting values to both compatible groups with one review per
definition reaches 1350 / 1077 / 299. Extending the same relaxation
to all 210 non-packaging parameters reaches 1410 / 1139 / 324.
A review is shared by all arguments and all sites for one destination,
so these are optimistic limits under a separate confirmation requirement
per destination. A default can be overridden by an unseen caller.
No score change.

### Capturing an incoming formal across lexical scopes

Run local_limits.rb on the previous paid formal graph. With a new
check per target (sharing parameter checks within one method), external
calls gain at most 13 and local reads 55. Free ceilings for 51 reads
without a visible assignment and 48 outer reads are 58 and 54.
The first group includes block arguments, whose values depend on
the yielding method. For instance, a hash iterator need not yield a
single value of the type of the receiver.

Run captured_formal.rb to trace the second group. Count block and
lambda boundaries from the precise read to the method, requiring
equality with Prism's lexical depth even for a depth-zero read. Require
a named positional or keyword formal, one definition, no nested
definition or class scope, no syntactic rebind of the name and no
screened reflective access. This is conditional on ordinary lexical
binding and no hidden write. A nested block reading an outer block's
same-name parameter fails the depth test. An assignment inside a
closure can change the value even after the enclosing method returns.
Only the source of a read is linked. No call result or block execution
is asserted by this rule.

The remaining local-only targets fall from 151 to 119. Of these, 51
have a matching name in block locals, 13 are written captures and
three have other bindings. These are screens, not dispatch proofs.
At 393 decisions (177 slots, 144 external contracts and 72 reviews),
base stays 343 / 295 / 39 and followers rise from 932 / 708 / 216 to
952 / 728 / 224. Coverage becomes 1295 / 1023 / 263. The additional
20 are net gains with a new witness, not necessarily the same targets
as the 32 released barriers.

The captured and omit_captured rows of paid_limits.csv repeat the
single and joint trials on CapturedFormal.gather. The four-class
ceiling is now 2056. Removing unseen calls, binding, local definitions
or receiver resolution costs 326, 285, 143 or 16 respectively.

### Yielding calls and unresolved argument values

Run yield_limits.rb on the captured graph. Of 51 name matches, 48
targets trace to a required block parameter at the read's actual
lexical depth, across 37 call sites. With all input types free this
reaches 1353 / 1081 / 284. Charging one confirmation per yielding
call, shared across all arguments and uses, gives 1320 / 1048 / 267.
This optimistic gain of 25 is below 40. A block local declared after
a semicolon receives no argument. Matching the binder alone does
not prove which values an implementation yields.

Run value_limits.rb for otherwise bound arguments with unknown values.
Of 98 targets, 55 have only sends at the unresolved inputs. The free
ceiling of 1358 / 1086 / 290 falls to 1325 / 1053 / 273 with one
review per destination definition. Local reads alone add at most 20.
Runs use the same 393 budget. No new result is asserted.

Run expression_limits.rb, mixed_limits.rb and container_limits.rb.
Of 107 mixed targets, granting every missing value while charging only
one review per affected target (shared across parameters of the same
method) for complex, receiver or external sends gives 1305 / 1032 / 280.
No ordinary expression form alone adds more than 21. Hashes and arrays
have free gains of 45 and 27. Recursing into their contents gives
these disjoint groups in priority order.

| First applicable leaf class | Targets | Free gain |
| --- | ---: | ---: |
| Splat | 2 | 3 |
| Call | 26 | 30 |
| Other expression | 5 | 5 |
| Empty nested or outer container | 27 | 23 |
| Reads with optional literals | 8 | 8 |
| Literals only | 4 | 3 |

The last two together add at most 11. Empty containers do not establish
the element type after writes. None of these grants enters coverage.

### One memoizing write, two uses of its result

Run memo_limits.rb and memo_sources.rb. Forty fields have one indexed
memoizing write and cover 75 targets including method returns. Granting
the right sides reaches 1374 / 1102 / 299. With a check for each of
the 35 direct right-side sends, shared between the field and result
of the same write, the ceiling becomes 1339 / 1068 / 286.

For an actual link require one indexed write, a single enclosing
definition without nested definitions, blocks, lambdas or screened
reflection, an ordinary send with a lexical destination and either a
unique indexed method or a lookup entry with unchanged name. Charge
a review of the send plus the source's existing proof or paid external
contract. A second assignment, such as resetting the field to a
different value, invalidates the transfer. A truthy previous value
may skip the send, so it must come from this same source. This
assumes field identity, complete store coverage, normal return and
the existing post-initialization convention. It says nothing about
a read before the first write. These are availability edges only.

Existing inputs support two fields and four targets without changing
the score. Allowing previously unregistered contracts at the same
unit price supports five fields and nine targets. With 174 slots,
146 contracts and 73 reviews the base is 343 / 295 / 39 and followers
are 953 / 729 / 223. The all-target gain of one costs one place in
the product-untyped audit under this witness. No type from the audit
was used to choose between witnesses.

The memo and omit_memo rows use MemoSources.gather with
extend_contracts enabled and MemoSources.connect after PaidLimits.prepare,
then PaidLimits.trials and JointLimits.trials. The joint ceiling is
2058, leaving 1483 uncovered even under the four free grants.

### Sharing an existing receiver check with incoming arguments

Run shared_site.rb. Follow each already charged receiver path back
to the corresponding Prism sends, including intermediate sends.
For ordinary non-constructor calls, match indexed definitions by name
and Binding.match, without assuming that lookup actually agrees. There
are 32 eligible blocked parameters across 21 path steps. For 29 there
is only one candidate fee. Granting every such parameter for free,
ignoring other callers and ambiguity, reaches 1329 / 1057 / 277.
The upper gain of 33 falls below 40. A same-name method on another
class could take the same arguments. No score change.

### A ceiling imposed by existing review obligations alone

Run review_floor.rb on the extended memo graph. Suppose every value,
including every receiver and external contract, is known for free.
Ignore missing targets and all downstream obligations. Retain only
the existing direct review gates on each target. Direct decisions
are excluded from credit as usual. This relaxation applies to added
input links that retain the existing gates. Alternative proofs that
discharge a gate can escape it.

Of 3934 targets, 3036 have no direct fee and 898 have one or more.
There are 894 distinct fee sets with 1673 review tokens. The code
checks that distinct sets are disjoint. The 483 single-token sets
cover 487 targets including four shared memo results. At 393 decisions,
even granting every other fact gives at most 3036 + 393 + 4 = 3433.
Keeping every path step yields exactly this same relaxed ceiling.
To reach 3541 requires the 483 single steps and another 18 two-step
paths, or 519 checks. Thus at least 108 more targets need a way past
these reviews at the fixed budget. This is a necessary condition only.

As a separate sensitivity test charge one additional confirmation per
definition with an unresolved incoming parameter and one per target
with an unresolved complex, external, receiver or constructor send.
Keep only the first existing fee and prioritize existing fees over
incoming and send classifications. This hypothetical independent
pricing gives a ceiling of 2467. Dropping the existing fees entirely
still leaves 3361 under these extra charges. These are conditional
bounds, not changes to the scoring model or measurements of valid
signatures. No product labels enter either counting argument.

### Which receiver checks could an alternative proof replace?

Run root_limits.rb with the four pairs. Keep value dependencies,
contract prices and memo reviews. Remove only the individual receiver
review tokens in one class at a time. These are optimistic ceilings
for replacing checks with proofs, not new accepted coverage.

| Root group | Targets | Total | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| All | 889 | 1724 | 1436 | 439 |
| External contract | 372 | 1555 | 1275 | 350 |
| Field | 115 | 1353 | 1071 | 297 |
| Parameter | 92 | 1342 | 1070 | 291 |
| Method result | 62 | 1320 | 1048 | 280 |
| Already in conditional closure | 13 | 1310 | 1038 | 268 |
| Mixed | 23 | 1298 | 1026 | 262 |
| Unmapped | 212 | 1296 | 1024 | 262 |

Run contract_limits.rb and contract_steps.rb with the RBS 4.3.0
directory before the pairs. For contract-only targets, partition by
owner after checking whether all indexed standard signature returns
are concrete. This permissive signature screen does not check activation,
applicability, type identity or dispatch. Even removing the entire path
for all 13 signature candidates adds only 8. No contract is made free.

| Contract family | Targets | Gain removing the whole path |
| --- | ---: | ---: |
| Other | 177 | 89 |
| Controller parameters | 78 | 79 |
| Active Record | 67 | 54 |
| Active Model | 30 | 25 |
| Signature candidate | 13 | 8 |
| Other controller | 5 | 2 |
| Mixed | 2 | 0 |

Removing only the first step of every contract path gives 1437 /
1159 / 298. Within the other group, class sends alone add 55 and
instance or mixed sends 34. Of the controller parameter targets,
four have only a single permit step on each path (+2). Other parameter
paths gain 75 with all steps free but 29 with only the first step
free. Reading a key can return nil, a scalar, an array or nested
parameters. A known wrapper does not justify eliminating later checks.
The first step of Active Record paths alone adds 29. A lookup on a
base class cannot exclude overrides on subclasses.

### How many targets need different evidence?

Run evidence_floor.rb on the memo graph. A target counts as unchanged
when it still has to satisfy its current direct stops, eligibility,
review and contract obligations. For a generous upper bound, erase all
ordinary slot dependencies (including all downstream effects), and
ignore every review or contract except one per unblocked target.

| Direct obligations | No review | Review |
| --- | ---: | ---: |
| Blocked or excluded, no contract | 1612 | 235 |
| Blocked or excluded, contract | 37 | 14 |
| Eligible without stops, no contract | 830 | 250 |
| Eligible without stops, contract | 557 | 399 |

Thus 1898 have a stop or exclusion and 898 have a direct review, with
249 in both. At least 1505 of the first group must become eligible and
obtain inputs. Counting that requirement again as review work would
overstate the deficit. The 830 with neither obligation get free credit
even if their ordinary producers are unknown. For the remaining 1206
eligible targets, retain the first review if present, otherwise one
contract. Each distinct token can credit at most the number assigned
to it in its own app. The largest 393 such groups cover 770 targets.
Consequently at most 1600 targets with unchanged direct obligations
can contribute. At least 3541 - 1600 = 1941 credited targets need
changed evidence. Even fixing all 1898 requires at least 43 further
changes. This counts affected targets, not independent rules or edits.

Giving each slot class the entire decision budget separately, the
same relaxed ceilings are 1146 of 2262 results, 347 of 1155 parameters
and 306 of 517 fields. Even spending all 393 permitted omissions in
one class requires changing at least 723 results and independently at
least 415 parameters. These bounds cannot be added to the overall
deficit. The observed witness remains 1296 / 1024 / 262.

### Evidence in generated methods and bundled declarations

Run origin_limits.rb with the four source/project pairs on the memo
graph. Bucket the 367 external contract tokens by their lookup entry,
checking the recorded method name before using source path suffixes.
Remove the cost of supplying a result contract only. All separate
receiver checks remain. This is a sensitivity test, not an assumption
that the source path establishes the return type.

| Origin | Contracts | Gain at 393 |
| --- | ---: | ---: |
| Remaining gem paths | 114 | 80 |
| Application paths | 53 | 34 |
| Controller paths | 28 | 23 |
| Attribute generator | 48 | 19 |
| Query delegation | 35 | 17 |
| Unresolved | 22 | 17 |
| Scope generator | 32 | 6 |
| Current attributes | 7 | 3 |
| Association generator | 28 | 1 |

Granting all four generator families reaches 1325 / 1053 / 261,
only 29 more overall. Granting every contract reaches 1498 / 1224 /
332. A generated reader may be overridden and an association target
may be absent. Neither generator name nor table column alone proves
a particular call result.

Run gem_evidence.rb for the 114 remaining gem contracts. Inspect the
package containing each recorded implementation under the isolated
gem root, without executing it. For 112 no sig/**/*.rbs file was
found there. Two have a matching owner and method with concrete
return candidates. Even granting both gives 1298 / 1026 / 262.
This does not prove activation, overload applicability or dispatch.
No files from an application's generated signatures are used.

One hundred match a unique Prism definition by line and name. Granting
all 100 reaches 1371 / 1099 / 289. Separate ceilings by shape are
31 for final calls (37 tokens), 25 for other final expressions (38),
11 for explicit exits (15), 5 for reads (6), and 3 for compound bodies
(4). Indirect definitions (14) gain 5. Tail syntax cannot establish
a return when an earlier conditional exit supplies a different value.
All individual groups are below 40. No grants enter the current score.

### Joint effects of producer contracts and subsequent lookup

Run generator_paths.rb. Relax only the receiver steps whose root is a
contract from the specified generator family. Retain all unrelated
checks, even on the same target. Compare with granting the result
contract alone and then both changes together. All gains use 1296
as the reference and are ceilings.

| Family | Result alone | Checks alone | Both | Result and first step only |
| --- | ---: | ---: | ---: | ---: |
| Attribute | 19 | 7 | 47 | 45 |
| Named scope | 6 | 25 | 45 | 31 |
| Association | 1 | 6 | 33 | 23 |
| Current attribute | 3 | 17 | 23 | 8 |
| Together | 29 | 55 | 149 | 107 |

The joint gain exceeds the sum of the two separate gains by 65.
The 124 targets include 230 downstream review steps. Joint coverage
is 1445 / 1166 / 307, or 1403 / 1125 / 284 for first steps alone.
Releasing a result obligation need not help while its consumer still
requires a check. Budget reallocation also contributes to this contrast.

Run declaration_paths.rb to require one matching model, a listed
attribute with generated owner, a named non-polymorphic association
with destination and generated owner, or a listed singleton scope.
This name screen does not read inferred types. It retains 34 attribute,
28 association and 28 scope contracts. Result grants alone reach
1313 / 1041 / 259, adding first steps reaches 1370 / 1095 / 271,
and granting all steps reaches 1393 / 1117 / 278. The last gain
splits into individual ceilings of 35, 33 and 29. No family alone
reaches 40. A nullable reader can give nil, a scoped method can
return a different object and a generated association can be
overridden. Declaration presence is insufficient to remove a check.

### Is lookup evidence uniform across indexed owners?

Run lookup_limits.rb with the four pairs. Screen the 1300 review
steps whose paths have a mapped root. Keep contract costs and remove
only the steps of the trial class. A method name with a single
recorded owner is a lead, not evidence of complete dispatch coverage.

| Name-level lookup evidence | Steps | Free gain |
| --- | ---: | ---: |
| Both source and opaque or alias entries | 770 | 193 |
| Multiple source locations | 350 | 54 |
| One owner and source | 115 | 18 |
| Different owners at one source line | 53 | 6 |
| No usable source location | 12 | 1 |

Run owner_returns.rb with the RBS directory before the pairs. For
the 770 mixed-quality steps, 576 have concrete standard signature
candidates for only some owners, 194 for none and zero for all.
Removing just the partially covered steps could reach 1432 / 1158 /
313, but the missing owners prevent this inference. Even full name
coverage would still require checking applicability and agreement:
two methods with concrete declarations can return Integer and String
respectively. Generated definitions sharing a source line can capture
different values. Keep all these review costs in the measured graph.

### What does a normal path demand of a parameter?

Run normal_limits.rb, eager_limits.rb and protocol_limits.rb. Identify
reads of unreassigned formals, checking lexical depth, and separate
explicit nominal tests. Intersect method-name support in the indexed
ordinary class snapshot for sends on a straight-line evaluation
prefix. The eager pass also descends into arguments, literals and
predicates, stopping before statements with explicit transfers or
exception handling. Do not enter closure bodies, conditional branches
or the arguments of safe sends. This screen need not find every
necessary use. The class snapshot is not a complete runtime universe.

Of 361 blocked formal targets with receiver uses, 15 have nominal
tests. The simple prefix finds 108 more, rising to 226 in the eager
pass. The remaining 120 are outside the eager screen. Of the 226,
32 have one indexed class, 26 have two to five, and 168 have more.
Granting all singletons gives only 34 extra places.

| Granted inputs | Total | Without actions | Untyped |
| --- | ---: | ---: | ---: |
| All receiver uses | 1668 | 1394 | 382 |
| Eager only | 1526 | 1253 | 309 |
| Eager with one review per parameter | 1315 | 1046 | 241 |
| One to five indexed classes | 1356 | 1084 | 265 |
| One to five with a review | 1302 | 1031 | 253 |

Only the missing stops are granted. Other producers and gates survive.
Even charging one new check per parameter regardless of message count
leaves a gain of 19 in the eager group. These are hypothetical grants,
not accepted argument types. A message may be handled dynamically,
an argument may raise, and a caller may deliberately pass an invalid
value. For example, a fallback rescue can return normally after a
missing method. Successful execution requirements do not describe
all incoming values. A nominal test can also just return false.

### Outcomes independent of argument types

Run outcome_limits.rb and outcome_checks.rb on the memo graph.
Screen explicit returns and expression tails together, including
conditional branches, rescue alternatives and both logical operands.
In a first relaxation grant the complete method result without inputs
to every matching target. This is a ceiling for the screened population,
not a Ruby typing rule. A predicate name can return a record, an
overridden comparison can return a symbol, and a match can return
an offset or nil. A raise may eliminate a normal exit entirely.

| Syntactic outcome group | Targets | Free gain |
| --- | ---: | ---: |
| Comparisons and negation | 76 | 77 |
| Predicate names | 99 | 72 |
| Containers plus optional literal exits | 32 | 35 |
| Mixed screened forms | 34 | 35 |
| Raise or fail plus optional literal exits | 19 | 20 |
| Literals | 158 | 7 |
| Self | 2 | 2 |
| Conversion names | 17 | 0 |

All screened forms reach 1543 / 1268 / 327. Comparisons, predicates
and conversions together reach 1444 / 1171 / 306 with no charge.
Only 76 comparisons and 77 predicate results in these three groups
are outside the current base. Give each of those an additional proof
for a single review, regardless of how many sends must be checked.
Even then the total is 1300 / 1029 / 258, a gain of four. Individually
the gains are one and three. The original paths survive: an internal
node can be derived as before or paid for by the review. Its public
target simply reads it. A direct choice of the public target cannot
help other targets, so there is no double credit. Keep the accepted
score unchanged.

### How wide must a new paid proof be?

Run individual_proofs.rb. Keep eligibility and the original graph.
Give each eligible non-base target its own additional proof costing
one review. The result is 1586 / 1320 / 422 including the unchanged
base of 343 / 295 / 39. The witness spends 319 on reviews (existing
and new) and 74 on external contracts. Independently, replacing each
new proof by a direct decision preserves downstream uses and loses at
most one credited target. Thus even without the exact replay the
ceiling is 1296 + 393 = 1689. This argument applies only to proofs
of single selectable targets with no other new edges.

Run batch_floor.rb for a broader test. Keep the 830 free credits from
the direct-obligation relaxation. Each of the 393 decisions can buy
either one existing bucket or a new proof covering at most b targets
with changed direct obligations. For an upper bound ignore overlap,
ordinary data dependencies and every further check. Existing buckets
larger than b contribute their excess over b, up to the budget.

| Maximum new proof width | Ceiling | Shortfall |
| ---: | ---: | ---: |
| 1 | 1600 | 1941 |
| 2 | 1922 | 1619 |
| 3 | 2279 | 1262 |
| 4 | 2648 | 893 |
| 5 | 3021 | 520 |
| 6 | 3396 | 145 |
| 7 | 3775 | 0 |

With no new free proofs and no expansion of existing buckets, some
new decision must cover at least seven targets directly. Seven is
necessary, not sufficient. A static rule requiring no review escapes
this bound, as does a proof that changes existing bucket membership.

Run signature_floor.rb. Even granting every argument and result
of a method together for one new decision gives a relaxed ceiling
of 2135. Of 1999 nonempty method groups only two cover seven or
more direct obligations. The calculation even permits counting a
target in both a signature and an existing bucket. No new free
evidence has been claimed in any of these trials.

### Can a common calling convention establish results across classes?

Run family_limits.rb, family_contracts.rb, family_shapes.rb and
family_evidence.rb with the four pairs. Within one app, group distinct
owners by method name, receiver mode, required and optional positional
counts, keyword names and requiredness. Exclude rest, block and
destructured parameters. Require a shared ancestor outside the listed
generic roots for the common group. These are free complete-target
ceilings. No type or review is accepted from a name match.

| Candidate set | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| All repeated shapes | 743 | 1770 | 1416 | 412 |
| Common ancestry excluding constructors | 685 | 1716 | 1362 | 394 |
| Controller group | 374 | 1468 | 1115 | 305 |
| Other shared ancestors | 194 | 1451 | 1178 | 327 |
| Record group | 117 | 1389 | 1117 | 292 |
| Common ancestor has same selector | 71 | 1357 | 1085 | 285 |

The last group excludes the owners being compared as evidence
providers. It has 46 results and 25 parameters. The remaining
common groups contain 278 results from families entirely composed of
actions and 265 other results plus 71 parameters. Granting the 278
action results alone reaches 1390 / 1037 / 280. Ignoring an action's
return at a framework boundary does not establish its Ruby type.

A separate screen compares outcome trees, whole method trees and
literal source text. The tree key keeps send names, safe navigation,
assignment mode, selected read names and child structure. Literal
values may differ, and it is not a semantic equivalence test.
Matching outcome trees or stronger forms cover 182 targets (+97),
whole trees or identical text 118 (+57), and identical text 108
(+55). Of 94 identical-text results, 52 share direct inputs without
a direct stop or gate. Granting those 52 changes 343 + 953 into
360 + 936, a net zero. Another 21 still have a stop or review (+24)
and 21 have different direct rows (+17). Even identical source such
as a call to price on self can select different implementations.
An ancestor definition is not a contract for its overrides.

### Lookup after the defining owner

Run override_limits.rb with the same pairs. Drop the sibling and
shape filters, then inspect the first same-name entry after the owner
in its lookup chain. Stop at missing tables. Aliases and incomplete
locations count as opaque. These disjoint screens use free alternative
proofs, including for parameters. The input rows include opaque parents.

| Screen | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| All | 299 | 1584 | 1308 | 401 |
| Constructor inputs | 95 | 1414 | 1142 | 325 |
| Results with locations outside /app/ | 103 | 1375 | 1102 | 298 |
| Other inputs | 63 | 1366 | 1094 | 297 |
| Results with /app/ locations | 32 | 1314 | 1042 | 268 |
| Other results | 6 | 1300 | 1028 | 264 |

No located result has a zero-formal body consisting solely of bare
super without an explicit block. Such a body would still need verified
dispatch and a result contract applicable to the actual receiver.
An early nil return or conversion after super breaks result transfer.

Run super_limits.rb to restrict that screen to a syntactic super
inside the body. This overcounts conditional and nested sends,
super() with no forwarded argument, and calls with converted values.
Even bare super may forward a reassigned local. A parameter transfer
would need unchanged binding, matching argument position, verified
dispatch and a contract covering the child input domain. Parent
acceptance by itself cannot specify that domain.

| Body contains super | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Constructor inputs | 21 | 1319 | 1047 | 278 |
| Results | 24 | 1315 | 1043 | 271 |
| Other inputs | 14 | 1312 | 1040 | 275 |
| Union | 59 | 1354 | 1082 | 300 |

Only 12 of 50 matching initializer definitions have this syntax.
The individual mechanisms each gain fewer than 40 even with free
answers. The union would require both input and result evidence.
No transfer is admitted.

### Repeated producers at method exits

Run producer_limits.rb. Within each app, inspect unique definitions
except initialize. Ignore literal alternatives for grouping only.
Require at least one call and a single selector across the remaining
screened leaves including explicit returns. For calls exclusively on
self use the first indexed definition at the lexical owner, grouping
by destination and location. Other calls use only the selector. Keep
groups of two or more results. Compare independent free outcome proofs.

| Screen | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| At least one other receiver | 623 | 1840 | 1540 | 450 |
| Self without matched location | 102 | 1405 | 1132 | 276 |
| Self with matched location | 359 | 1386 | 1075 | 291 |
| Of these, groups of 2–6 | 110 | 1348 | 1069 | 287 |
| Of these, groups of 7+ | 249 | 1334 | 1030 | 266 |
| Union | 1084 | 2038 | 1698 | 488 |

The widest located groups gain only 38. Defer them. The largest
remaining opportunity requires resolving receivers. Neither the
selector nor a lexical lookup fixes dynamic dispatch. Even one
implementation can return an argument of varying type. A proof must
also include skipped literal alternatives, safe navigation and exits
from blocks. No new type or review credit is taken.

Run receiver_origins.rb to split the 623 results by walking back
through send receivers to the first non-call expression. A bare
send starts at self. A local may also be a formal. These are
syntactic roots, with no claim of constant resolution or provenance.

| Receiver root | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Send on self | 259 | 1537 | 1264 | 326 |
| Local | 93 | 1390 | 1116 | 312 |
| Send on constant | 81 | 1373 | 1093 | 293 |
| Direct constant | 110 | 1364 | 1082 | 287 |
| Instance variable | 38 | 1329 | 1052 | 277 |
| Other expression | 40 | 1327 | 1055 | 273 |
| Mixed roots | 2 | 1298 | 1026 | 262 |

Defer the final three groups. Finding the first method on self
does not identify the receiver of the next send if the result
depends on the arguments or the dynamic class.

Run first_producer.rb for the 259 self chains. Require a matching
original name and line at the first indexed location. Check the
installed RBS core and stdlib for concrete return candidates before
looking for a unique source definition by key, then split by path.
No source candidate had a single literal statement.

| First hop | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Gem location | 136 | 1422 | 1150 | 286 |
| No matched location | 59 | 1351 | 1079 | 272 |
| Unique source key | 46 | 1338 | 1065 | 282 |
| Other location | 15 | 1311 | 1039 | 270 |
| Concrete signature candidate | 3 | 1299 | 1027 | 262 |

These grants replace the entire outcome. A source key can refer to
a different definition after reopening. A signature match neither
proves the actual receiver nor certifies the next call. No credit
was taken for either assumption. Pause repeated producers after
three unchanged trials.

### Local roots of return expressions

Run local_roots.rb. The 93 repeated-selector results with local
receivers split into 58 formal, 21 prior assignment, 7 conditional
and 7 complex candidates. Extend the screen to any method with at
least one exit reading a local directly or via a receiver chain.
Keep the original denominator and grant the whole result separately
for each row.

| Local root | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Formal without detected write | 139 | 1438 | 1166 | 345 |
| Single prior top-level assignment | 87 | 1384 | 1108 | 309 |
| Other single assignment | 36 | 1336 | 1063 | 284 |
| Complex binding | 28 | 1332 | 1057 | 291 |
| Mixed | 9 | 1305 | 1033 | 270 |

This is a name and syntax screen. It does not resolve shadowing,
other return alternatives, binding mutation or result contracts of
calls on the local. For example, a conditional assignment may leave
the variable nil. Defer complex and mixed groups.

Run formal_exits.rb to split the 139 formal candidates by the
operations between each detected formal and the exit. The baseline
columns count only the candidate results themselves. The last three
columns include downstream changes after granting all results in
one row and replaying the same budget.

| Formal path | Targets | Base | Followers | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Multiple sends | 60 | 4 | 0 | 1363 | 1091 | 302 |
| One send with arguments, no block | 23 | 0 | 2 | 1320 | 1048 | 272 |
| One send without arguments or block | 18 | 0 | 0 | 1314 | 1042 | 270 |
| One send with block | 14 | 0 | 3 | 1309 | 1037 | 271 |
| Mixed paths | 10 | 0 | 1 | 1307 | 1035 | 271 |
| Direct | 14 | 0 | 9 | 1305 | 1033 | 268 |

Only multiple sends clear the gain threshold. Direct paths still
need every other exit checked. Returning an item on one branch and
nil on another cannot be typed as just the non-nil input. Calls
such as item.price.to_s require intermediate dispatch evidence.

Run prior_exits.rb for the 87 single prior assignments. Distinguish
returning the local from sending another message to it.

| Path | Targets | Base | Followers | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Further send | 51 | 4 | 1 | 1349 | 1073 | 292 |
| Direct from call | 25 | 0 | 5 | 1320 | 1048 | 272 |
| Direct from array or hash | 5 | 0 | 0 | 1301 | 1029 | 264 |
| Other direct | 5 | 0 | 0 | 1301 | 1029 | 266 |
| Mixed | 1 | 0 | 0 | 1297 | 1025 | 263 |

One assignment does not guarantee a stable element type. Appending
to an empty array before returning it changes its contents without
rebinding the local. Only the further-send group clears 40. Pause
local roots after three unchanged trials.

### First calls on constants

Run constant_roots.rb on the 81 chained and 110 direct candidates.
For relative names flag any indexed nested suffix match before trying
the top-level name. Look up the first singleton call, including new
itself rather than initialize. Require a location with an integer line
and matching original name. Grant whole outcomes separately.

| Screen | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Nested suffix match | 67 | 1357 | 1083 | 293 |
| Gem location | 64 | 1343 | 1061 | 274 |
| No matching location | 28 | 1317 | 1039 | 266 |
| App location | 16 | 1304 | 1032 | 265 |
| Unknown name | 6 | 1301 | 1029 | 264 |
| Other location | 10 | 1299 | 1027 | 263 |

A nested Shop in an unrelated module need not shadow Shop at the
call site. Even ::Shop.new may be an overridden factory. No signature
or dispatch credit is taken. Defer the last four groups.

Run constant_scopes.rb on the 67 suffix matches. Track actual
class and module nesting, then check indexed ancestors for the first
constant component. A compact class Branch::Store does not introduce
Branch as a lexical scope. Set singleton class bodies aside.

| Screen | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Top-level gem candidate | 45 | 1335 | 1062 | 285 |
| No matching location | 13 | 1313 | 1040 | 268 |
| Other location | 6 | 1298 | 1026 | 263 |
| Singleton context | 1 | 1297 | 1025 | 262 |
| App location | 1 | 1297 | 1025 | 263 |
| Lexical collision | 1 | 1297 | 1025 | 262 |

All individual gains are below 40. The index may omit constants,
including non-module values. No new dispatch proof is established.

Run constant_gems.rb on the original 64 gem candidates. Inspect
the installed package's sig directory and source at the first
singleton call location. No candidate matched a concrete return
signature. Group the rest by the indexed definition's syntax.

| First method | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| No unique matching def at line | 32 | 1327 | 1048 | 269 |
| Other final expression | 10 | 1305 | 1030 | 264 |
| Final call | 4 | 1300 | 1028 | 262 |
| Final variable read | 12 | 1298 | 1026 | 263 |
| Compound body | 1 | 1297 | 1025 | 262 |
| Explicit return present | 5 | 1296 | 1024 | 262 |

An indirect location can designate the same macro invocation for
multiple methods with different results. A final variable read still
depends on the writes. All gains fall below 40. Close the constant
screen without adding type or lookup assumptions.

### Repeated actual arguments within a caller

Run shared_actuals.rb. Match each selector (new to initialize) to
unique definitions with compatible simple argument binding. Require
at least two call nodes in a caller body and two target parameters
across them. Group depth-zero locals and fields by name, self by
syntax, and bare zero-argument calls by selector. Grant the entire
parameter row for each candidate. Groups can overlap.

| Expression | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Union | 162 | 1425 | 1153 | 318 |
| Local | 126 | 1401 | 1129 | 310 |
| Field | 36 | 1320 | 1048 | 273 |
| Self | 4 | 1300 | 1028 | 262 |
| Bare call | 2 | 1297 | 1025 | 262 |

Only locals clear 40. The screen allows unrelated owners, nested
scopes and intervening writes. Even a stable actual at two calls
cannot exclude other inputs to the same parameters.

Run actual_reviews.rb. Require the existing syntactic owner match.
Then separately restrict to formal names without detected rebinding,
nested scopes or listed reflective calls. Neither screen establishes
dispatch or caller completeness. The paid sensitivity grants all
value evidence, retains direct review edges and adds one check per
matched call occurrence shared by its parameters.

| Screen | Slots | Calls | Free total | Replacement total | Stops only (all / without actions / untyped) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Syntactic owner | 83 | 89 | 1356 | 1275 | 1303 / 1031 / 264 |
| Formal subset | 39 | 41 | 1311 | 1273 | 1296 / 1024 / 262 |

Mandatory replacement removes existing proofs and can lower coverage.
The stops-only trial preserves rows without direct stops. It changes
35 rows in the first screen and one in the second. The former gain
of seven assumes free values even for unrelated incoming calls.
The latter gives no gain. A reassignment between calls invalidates
identity, and even the same reference can be mutated. Neither trial
changes the accepted baseline.

### One expression occurrence across slot kinds

Run assignment_overlap.rb. Associate the same Prism leaf object
with exits, instance writes, matched actuals and depth-zero reads of
formal names. Require at least two slot kinds in the fixed targets,
then retain only rows with a direct stop. Grant each entire stopped
row as an optimistic screen.

| Kind | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Union | 159 | 1517 | 1225 | 363 |
| Parameters | 71 | 1424 | 1152 | 329 |
| Returns | 45 | 1346 | 1054 | 278 |
| Fields | 43 | 1339 | 1067 | 281 |

This matches an occurrence, not repeated source text. It still
overcounts reassigned formals, nested scopes and alternate exits.
One shared value does not force equality of whole-slot types when
either side has independent inputs.

Run overlap_inputs.rb to inspect the opposite row for each of the
71 stopped parameters. Prefer a row depending only on that parameter,
then any row mentioning it. Free grants are for the parameter only.

| Existing dependency | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Sole input | 50 | 1396 | 1124 | 313 |
| One of several obligations | 18 | 1321 | 1049 | 277 |
| No input edge | 3 | 1299 | 1027 | 265 |

For a stopped parameter and a target depending solely on it, even
an exact reverse edge would leave a cycle with no seed. Deciding
the parameter already unlocks the other target for one decision.
The free gain of 100 therefore cannot be claimed by reversal.
A conditional nil exit also prevents treating a mixed result as
identical to its argument. Defer both smaller groups.

Run assignment_sources.rb to test whether an unresolved method
result can share the value of its final instance assignment. Require
one visible store, one matching stop on each side, no other graph
inputs, and no explicit return, nested scope or listed reflection.
Retain the existing field identity, store completeness, initialization
and normal-result premises. The RHS still needs a decision. This
introduces no separate dispatch because the same occurrence supplies
both values. Reject an early nil return or a second store.

Six pairs survive. Deriving the result from the field gives
1296 / 1023 / 261. Deriving the field from the result gives
1296 / 1024 / 262. Both have 343 base and 953 followers. Neither
is adopted. Matching stop labels alone cannot distinguish multiple
stores, so the single-store restriction matters.

### Indirect entries for parameters without a visible call

Run indirect_entries.rb. Match names in the app Ruby input to the
271 parameters with a direct no_visible_call stop. Prioritize literal
method references, dynamic sends, symbol blocks, selected callback
registration forms and remaining positional symbols, in that order.
No literal method reference or dynamic send matched.

| Candidate | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Union | 13 | 1311 | 1039 | 269 |
| Other positional symbol | 10 | 1308 | 1036 | 267 |
| Symbol block | 2 | 1298 | 1026 | 264 |
| Callback | 1 | 1297 | 1025 | 262 |

These are free grants to entire parameter rows. A symbol may just
be a cache key. A symbol block takes its receiver from the first
yielded value, so a single yield need not supply any method argument.
Computed names and unrecognized registration APIs remain outside this
screen. Defer all groups.

### Cost of confirming compatible indirect argument bindings

Run actual_origins.rb on the current graph. For 78 possible actuals
and 18 default-only matches with a parameter shape stop, classify
all compatible bindings by expression kind. The paid sensitivity
keeps existing direct checks and adds one per call span and candidate
destination, shared across its parameters. This gives 157 distinct
checks before selection. Values are granted for free in both screens.

| Candidates | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| All free | 96 | 1421 | 1149 | 339 |
| With checks | 96 | 1356 | 1084 | 302 |
| Calls as values | 42 | 1355 | 1083 | 300 |
| Mixed | 26 | 1329 | 1057 | 285 |
| Literal | 12 | 1309 | 1037 | 268 |
| Local | 9 | 1307 | 1035 | 268 |
| Field | 4 | 1301 | 1029 | 265 |
| Other | 3 | 1300 | 1028 | 262 |

The paid replay uses 152 slot, 139 external and 102 review decisions.
Matching syntax does not establish a receiver or a complete set of
callers. In particular a default can be overridden. No gain is
credited. Only the call-valued group individually gains at least 40.

Run actual_producers.rb for the 42 call-valued rows. Add a separate
check per distinct producer expression as well as the receiving
call and candidate checks. Granting the value still reaches only
1302 / 1030 / 270, with 157 slot, 141 external and 95 review
decisions. This is a sensitivity trial under these charges.

For a narrower trial require all matched expressions to be simple
self sends outside nested scopes with a located original selector
and an existing method or external row. Keep both checks and require
the source rows. Five parameters qualify. Replay gives 1296 / 1024 /
262, with 174 slot, 146 external and 73 review decisions. A different
receiver, an alias or a nil-safe call defeats this source screen.
Neither trial proves caller completeness. No accepted change.

### External results and follow-up dispatch together

Run external_pairs.rb. Partition external tokens by whether they
root an indexed receiver path and how many distinct projected rows
directly consume them. Retain unrelated checks and direct stops.
Each cell shows all / excluding actions / product untyped after
393 decisions. The grants are independent counterfactuals.

| Consumers | Tokens | Path steps | Result only | Checks only | Both |
| --- | ---: | ---: | --- | --- | --- |
| All | 367 | 710 | 1498 / 1224 / 332 | 1555 / 1275 / 351 | 1858 / 1571 / 478 |
| 7+ | 16 | 334 | 1305 / 1032 / 263 | 1474 / 1198 / 324 | 1490 / 1214 / 335 |
| No rooted path | 210 | 0 | 1469 / 1193 / 337 | unchanged | 1469 / 1193 / 337 |
| 2–6 | 50 | 225 | 1311 / 1038 / 264 | 1367 / 1092 / 294 | 1416 / 1140 / 318 |
| At most 1 | 91 | 151 | 1300 / 1029 / 262 | 1304 / 1032 / 262 | 1386 / 1113 / 288 |

Granting all results and downstream checks gives 1330 base plus
528 followers with 264 slot and 129 remaining review decisions.
The joint gain exceeds the sum of the separate gains by 101.
For the 16 most shared roots, checks alone recover 178 of the 194
joint gain. Neither a return contract nor a high use count proves
subsequent lookup. The baseline remains unchanged.

Run wide_paths.rb. Separate the two repeated framework readers by
indexed owner and receiver mode. All other wide roots are pooled
as a comparison, not a single implementation.

| Wide roots | Rows | Steps | Checks only | Both |
| --- | ---: | ---: | --- | --- |
| Remaining ten | 78 | 140 | 1370 / 1095 / 297 | 1380 / 1105 / 303 |
| StrongParameters reader | 79 | 149 | 1375 / 1102 / 292 | 1379 / 1106 / 294 |
| Validation errors reader | 30 | 45 | 1321 / 1049 / 260 | 1323 / 1051 / 262 |

The validation group falls below 40. For the parameter reader,
the first call on a parameter object and a subsequent call on
a fetched value need separate evidence. A scalar can be fetched
even when the reader itself returns the expected object.

Run parameter_steps.rb with the four pairs. All 88 first steps
match the original owner, name and framework file under lookup
on ActionController::Parameters. There are 61 later steps.
Keeping root result costs, removing just first checks gives
1329 / 1056 / 278. Removing just later checks gives 1298 / 1026 /
261. Removing both gives 1375 / 1102 / 292. The combined gain
exceeds the sum of isolated gains by 44. This includes changes
in the selected decisions.

The lookup is conditional on the receiver. Assigning a truthy
non-hash object through the parameter setter can invalidate it.
A scalar returned by require does not inherit Parameters lookup.
Neither isolated screen reaches 40. No check is removed from the
baseline.

### External results without a rooted review path

Run terminal_contracts.rb. Of the 367 external tokens, 210 have no
receiver request rooted at that token. Group these by indexed origin
and grant only the result contract, keeping every check in place.
The application group consists of external tokens with app locations.

| Origin | Tokens | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Other gem source | 82 | 1365 | 1093 | 296 |
| Application | 39 | 1328 | 1056 | 279 |
| Generated | 41 | 1319 | 1047 | 276 |
| Controller | 21 | 1317 | 1045 | 276 |
| Unresolved | 16 | 1312 | 1040 | 273 |
| Query | 11 | 1307 | 1035 | 266 |

Only the first group gains at least 40. The controller grant changes
343 + 953 into 610 + 707. Counting the increase in base alone would
overstate the net gain of 21. No new contract is assumed.

Run terminal_bodies.rb to split the 82 remaining gem tokens by
packaged signature and body evidence. Favor a concrete signature
candidate. For a nil tail require a statements body without explicit
return, yield or listed reflection. The screen is conditional on
actual dispatch and ordinary control. An early return in a block
can bypass a nil tail. A signature does not confirm the callee.

| Evidence | Tokens | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| Expression, explicit exit or compound | 42 | 1330 | 1058 | 283 |
| Final call | 27 | 1320 | 1048 | 277 |
| Read or indirect | 10 | 1304 | 1032 | 266 |
| Packaged signature candidate | 2 | 1298 | 1026 | 262 |
| Nil tail candidate | 1 | 1297 | 1025 | 262 |

No group reaches a gain of 40. These are result-only sensitivities.
Keep the same type and lookup obligations in the accepted graph.

### Exactly one direct stop with remaining inputs already available

Run single_barrier.rb. Freeze the current 393-decision witness to
identify candidates. Exclude missing targets and require exactly one
stop edge. For a selected target, replay without its own decision
before counting a paid dependency as available. Replace only the
stop with free evidence and replay the usual budget. A stop is a
graph obligation and can represent many missing callers or paths.

| Other inputs | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| None | 1260 | 2737 | 2398 | 835 |
| Available at baseline without decisions | 98 | 1398 | 1118 | 291 |
| Require decisions | 33 | 1334 | 1057 | 271 |
| Union | 1391 | 2877 | 2525 | 873 |

The union gives 1954 base and 923 followers, still 664 short.
Isolated gains by stop are unseen call 326, complex call 291,
parameter shape 284, external call 152, local binding 121,
expression 86, unknown value 77, container 64, complex store 61,
memoization 43, external constructor 42, control flow 27 and
argument shape 5. Defer the final two. No grant is adopted.

Run unseen_consumers.rb. Of 271 unseen-call arguments, 36 already
consume one decision each in the current witness. They have 26, 9
and 1 instances with one, two and three direct users respectively.
Partition the rest by distinct nonmissing target rows naming them
as a source. A consumer with its own stop is still blocked.

| Argument group | Targets | All | Without actions | Untyped |
| --- | ---: | ---: | ---: | ---: |
| No direct user | 182 | 1478 | 1206 | 332 |
| Already chosen | 36 | 1368 | 1096 | 300 |
| One user without a stop | 44 | 1356 | 1084 | 290 |
| Multiple users, some without a stop | 4 | 1303 | 1031 | 263 |
| All users blocked | 5 | 1301 | 1029 | 265 |

Granting all 182 without users changes only the base. It adds zero
followers. This describes the projected graph, not whether a method
reads its arguments in Ruby. No missing caller is inferred.

The previous question ended with unseen_reads.rb. Among 182 arguments
with no graph user, 27 were read inside exit receivers, 72 elsewhere
inside exit expressions, 78 only outside those expressions and five
had no matching read. Replacing stops on 43 affected results with
hypothetical input links gave 1296 / 1024 / 264. No links adopted.

### Value provenance, first pass

Run value_lineage.rb. The Read Corpus Closure assumption treats the
read code as the whole static corpus. It does not eliminate unknowns
from eval, dynamic definitions, method_missing, external inputs or
unreadable gems. Keep all checks. This pass classifies the local role
of each projected target, before validating transfer or origin sites.
Multiple value edges take precedence as a join even if an input is
unknown. A single value needing a receiver check stays untraced.
Missing targets remain in the denominator. Method references to
indexed application results are candidate transfers of the result.
Input includes generated readers, query boundaries and params.
Application transformations include local container construction.
An external constructor is classified syntactically with unknown
class. No role is a proof of a finite receiver set.

Of 3934 targets, 151 are literals (including implicit nil), 43
constructors, 55 DB or external inputs, 284 library transformations,
79 application transformations, 390 candidate transfers, 1116 joins
and 1816 untraced. Reasons for the last group are review 614,
no visible caller 271, parameter shape 240, complex call 239,
external call 95, local binding 88, expression 66, complex store 55,
unknown value 53, memoization 39, control flow 23, unresolved
external 17, missing 11 and argument shape 5. Do not count
transfers or repeated external contracts as shared origins yet.

### Generation sites and value-preserving paths

Run origin_sites.rb. Count distinct expression spans separately
per app. A library or input boundary identifies a value at its call
site, not a common value across all calls to that API. Its class can
remain unknown. Start with a single non-joined role and an explicit
expression in a unique method body. Exclude early returns, nested
scopes, listed reflection and dynamic sends. A field requires a single
visible plain store in the method's top-level statement list. Never
follow a later field read in this pass. A final field assignment and
the returned RHS share one occurrence.

Under Read Corpus Closure plus existing body, field and store
identity premises, 423 expressions cover 442 immediate locations
(393 results and 49 fields). There are 404 singletons and 19 pairs.
Top 10/50/100 cover 20/69/119 of 3934. Additionally following
single-source self calls with a matching first indexed owner and
original selector adds 12 results conditional on exact dispatch.
Cycles without a source never enter the count. This conditional view
has one site reaching six, one reaching three, 24 reaching two and
397 reaching one. The top 10/50/100 reach 25/81/131, or
0.64%/2.06%/3.33%. These are screened counts, not a global upper
bound. The 31 extra locations are not 31 saved decisions. Unknown
receiver classes and all review obligations remain unchanged.

Run bound_sites.rb for the last classification pass. Allow a
single compatible self call in the parsed corpus with an indexed
owner match and a unique simple argument binding. Require caller
completeness and ordinary dispatch as explicit conditions. Reject
rebound formals. Only traverse a plain local assignment of a
literal immediately before its read with no second write.

This adds one parameter site to the immediate view. Per-app
occurrences pooled across the four apps now give 424 sites reaching
443 immediate slots and 455 with the conditional transfers. The
latter distribution is 398 singles, 24 pairs, one triple and one
six. Top 10/50/100 still reach 25/81/131 of 3934. No selected slot
decision in the current witness falls in those 455, so coalescing
selected slots by these origins saves zero of the 174 slot choices.
Keep 146 external decisions and 73 reviews unchanged. The other
3479 slots have no accepted single-site path in this pass, including
joins and opaque producers. This does not imply distinct origins
for those slots. No finite receiver inference follows from a shared
boundary occurrence.

### Receiver pass 1 of 10: allocation pool

Run allocation_pool.rb. Within each app collect literal classes and
constant spellings at new/allocate from the pinned app input and
the lib trees identified by that app's recorded gem locations.
The four pools grow from 31/51/35/61 spellings to 3583/3784/4544/4073
after parsing 4587/4697/7751/7041 gem Ruby files respectively.
A spelling is a candidate only. Factories, singleton calls, implicit
allocations, absent packages, missing locations, native code and
lexical resolution are not exhausted by the scan.

Under Read Corpus Closure retain an unknown member in the global
pool for external inputs, unreadable or unindexed gems, eval,
dynamic definition, method_missing and other dynamic behavior.
Consequently 0 of 898 rows have a finite receiver set, 0 have proven
unique dispatch and 0 waive a check. As an optimistic diagnostic only,
count indexed instance owners with a matching original selector and
source line on the named classes. Require a match on every step for
every request in a row. There are 96 rows with one visible owner per
step, 614 with multiple candidates somewhere, 179 missing a match and
9 with additional unaligned gates. The 96 are a ceiling for this
pool's singleton screen, not an upper bound on flow-sensitive results.
All 1677 review edges remain in force.

### Receiver pass 2: literal roots

Run receiver_flow.rb. Recover the literal class at the beginning
of an indexed request, including the existing local substitution
under its single dominating write, binding identity and no hidden
write premises. This is the class of the receiver object, not of
its elements. Keep every external slot, nonliteral root, later
result and unaligned gate unknown. A receiver row is finite only
if every check in it has a nonempty set without unknown. Opaque
lookup, including native implementations, cannot establish a unique
indexed source here.

Under these premises, 26 of 1677 steps have finite receivers, five
have a unique indexed source. Across all 898 targets the corresponding
numbers are 14 and four. The four are conditional on unmodified
indexed lookup. No dynamic replacement or argument compatibility
proof is claimed, hence zero unconditional dispatch proofs and zero
waivers. There are 884 rows with an unknown receiver. For example,
an array literal fixes Array but the first element can have any class.

### Receiver pass 3: constructor branches in cached readers

Run cached_receivers.rb. Match the pinned original method by file,
line and name. Require a single memoizing assignment whose RHS ends
in the expected constructor spelling. The candidate class is one
possible value, conditional on constant identity and ordinary new.
The cached branch, dynamic replacement and external values remain
unknown. In particular the parameter setter can store a truthy
non-hash unchanged. A preexisting cache bypasses allocation.

There are 88 parameter and 48 error roots including low-frequency
ones. Keep unknown in the actual run. Counts stay at 14 finite,
four conditionally unique in the index, zero established without
lookup premises and zero waived. The second output is a separate
counterfactual assuming exact cache and constructor identity. It
would reach 76 finite and 66 index-singleton targets, 62 more
of each. Do not promote this sensitivity to the measured series.

### Receiver pass 4: visible cache writers

Run cache_writers.rb on the four pairs. Scan app and indexed gem
lib sources for instance writes in lexically named instance methods.
Intersect the names with each result or field owner's recorded object
ancestors. A parameter target does not identify its caller's class.
Flag reflective writes with a matching or nonliteral field name
before other assignments. This is a may-write screen, not execution
evidence. An unrelated reflective write can be a false positive.

All 48 errors requests have only the recognized allocation or nil
reset among these writers. Of 88 params requests, 66 have a possible
reflective writer and 22 need caller ownership. Setter inputs remain
unknown regardless of reflective writes. Generated methods, unindexed
writers, subclasses, deserialization and overridden allocation remain
open for errors. The absence of a visible competing store cannot
remove unknown. Counts remain 14 finite, four indexed singletons,
zero unconditional dispatch proofs and zero waived targets.

### Receiver pass 5: follow expression roots

Run expression_flow.rb to reconstruct each original request from
the source scan and retain its receiver expression by node identity.
Follow parentheses, statement tails, simple assignment results and
the existing lexical substitutions. Union branch results, including
nil on fallthrough and unknown on any unresolved alternative. Keep
both short-circuit operands as an overapproximation. Do not treat an
unresolved method result as the receiver's class.

Of 898 targets, 16 have finite sets for every step including five
with a single indexed owner for each send. Of 1677 steps, 29 are
finite including six indexed singletons. The remaining 882 targets
have unknowns. This adds two finite targets without eliminating
a review. Ordinary control and binding premises remain conditional.

### Receiver pass 6: source calls and positional shapes

Run call_shapes.rb. Reattach the original call chain by expression
identity and ordered selector names to all 1019 receiver requests.
The nine extra memo checks still lack a corresponding request.
Reject splats, keyword hashes, forwarded arguments, blocks, setters
and safe navigation in the positional screen.

The printed flow is a sensitivity trial only. If opaque zero entries
on the core class are the standard Array compact/join or String
addition/append implementations, compatible argument counts permit
a normal-result candidate on the next step. This would raise finite
targets from 16 to 23 and finite steps from 29 to 39. A zero entry
does not identify a particular native implementation. An extension
can replace it without providing a Ruby file location. Keep the
actual counts at 16 finite, five indexed, zero unconditional and
zero waived. No arity check alone establishes argument types.

### Receiver pass 7: match the pinned implementation

Run pinned_dispatch.rb. For a singleton receiver class, compare the
indexed location to a locked package version or Git checkout revision
prefix, require a file inside the installed gem tree, parse the
original owner, mode, selector and line, and check the argument
layout. A matching checkout name alone is insufficient. Do not
use product signatures or a presumed native implementation.

Of 1677 steps, 1648 remain unknown, 23 lack usable indexed source,
and six match all of these checks. Five of 898 rows match throughout.
All 16 finite rows remain finite. These five still need the actual
lookup to agree with the index. A late prepend or a singleton override
can change that lookup. No unconditional proof or waiver follows.

### 204. Conditional slot flow (receiver pass 8)

Run slot_flow.rb. Union all normal inputs, requiring every source to
resolve from a primitive literal. Reject cycles without complete
evidence, conversions, constructor assumptions and missing sources.
Even granting exact bodies, dispatch, complete calls and post-init
stores, only 3/90 result, 2/114 parameter and 0/140 field requests
gain candidates. The other requests have 433 external keys and 242
expressions. Finite steps rise from 29 to 34 and complete rows from
16 to 18, still five indexed. These are sensitivity results only.
An unobserved caller can pass a different class. Keep unknown in
the primary count and retain every review.

### 205. Whole-row ceilings (receiver pass 9)

Run receiver_limits.rb. Symbols here tag missing evidence only, never
actual classes. Later steps and unmatched gates retain unknown. Among
898 rows, 16 are finite, 362 require multiple blocker families and 520
have one family. Additional rows possible by resolving a single family
(first-step requests in parentheses): other external 123 (232),
expression 123 (242), result 58 (90), formal 55 (114), field 48 (140),
params 32 (88), Querying 32 (65), errors 30 (48), downstream or unmapped
19. All external families together could add 218 rows including one
mixed row. These ceilings hold other evidence fixed. They do not
establish a single lookup or waive a review.

### 206. Receiver retrospective and selector ceilings (pass 10)

Run selector_limits.rb. Of 898 rows and 1677 checks, only indexing
could independently cover at least 40 whole rows by selector alone.
54 rows use only indexing (69 steps), 53 use exclusively one ordinary
argument. None of the 69 steps has a finite receiver. Of 68 unary
steps, 28 start from params, 6 other external, 8 formal, 15 expression,
7 field, 2 later and 2 result. A Hash default proc and an application
override can behave differently even at identical arity.

After ten passes, finite 16, proven unique 0, waived 0. Visible
allocations omit dynamic inputs, cached readers admit other writers,
and indexed definitions do not exclude later replacements. Even
perfect dispatch for all finite rows cannot clear 40. Next question:
can a single proof of cache provenance and lookup stability cover
multiple selectors across both framework readers? Check the joint
ceiling with argument shape before attempting any waiver.

### 207. Sharing a cached-reader premise

Run shared_readers.rb. In a separate sensitivity run, suppose both
cached readers always yielded the class constructed on a miss. The
strict sets still contain unknown. With the pinned body and binding
checks, matched steps rise from 6 to 76, but whole rows only from
5 to 25. 66 steps fail the current shape check (not necessarily
invalid calls), 23 remain opaque and 1512 unknown. Defer the reader
premise alone (+20). A truthy value installed by a setter can bypass
the constructor entirely. No review is removed.

### 208. Positional calls to variadic definitions

Run rest_dispatch.rb. All 66 shape failures had rest or keyword
rest formals. Check ordinary positional calls with no post parameters,
destructuring, required keywords, forwarding or splats. Keyword rest
does not absorb excess positional arguments. A block parameter may
be absent at the call. This verifies argument acceptance only.

On four apps 61 of 66 pass. Under both reader assumptions matched
steps rise from 76 to 137, whole rows from 25 to 63. Five steps
still lack evidence. Without those assumptions only six steps
and five rows match. Thus the combined ceiling above the strict
match count is 58 rows. No cache or lookup stability proof follows,
and no review cost changes.

### 209. Replay existing review keys

Run review_overlap.rb. Match by application, target, request index
and step, never by selector. Only step zero has evidence. Of 137
matches (6 strict, 85 hypothetical params, 46 hypothetical errors),
only two params checks intersect the 73 existing paid reviews.
The other 71 have no match. Replay unchanged at 174 slots, 146
external and 73 reviews for 343 + 953. This intersection bounds
savings on this selection only. It says nothing about alternative
selections. After three unchanged passes retire the cache route.

### 210. Retrospective on fixed decisions

Run fixed_barriers.rb. Freeze 174 slots (67 results, 94 parameters,
13 fields), 146 external and 73 reviews. Never spend released
budget. Structurally supplying every review gives 1416 vs 1296,
every external contract alone 1346, both 1762. Thus 296 additional
targets require both kinds of evidence (466 minus 120 minus 50).
No free evidence is assumed in the primary score. The remaining
1987 eligible unpaid targets include 1734 direct stops and 253
downstream or cyclic. Together with 174 paid slots and 11 excluded
from the structural replay these reconcile to 3934.

No measured gain in ten passes. The two cache assumptions overlap
only two paid checks. Next test whether joint targets share a
producer with a verifiable return and a verifiable first dispatch.
Keep separate evidence for each, including dynamic lookup gaps.

### 211. Pairing unpaid contracts and first dispatches

Run joint_sources.rb. For each of the 296 joint targets walk back
to all unpaid forced inputs, stopping at known values. Compare
external keys within one app to the roots of step-zero checks.
160 have complete correspondence, 121 partial check coverage,
2 another external input and 13 no pair. This is key equality,
not proof of instance identity or dispatch. Among complete rows,
generated Rails readers and scopes account for 66 (26 attributes,
20 associations, 18 scopes, 2 current). No single subgroup reaches
40. Test whether a shared generated-definition check covers them.

### 212. Generated-source screening

Run joint_generators.rb. Require a locked package or checkout prefix,
a readable installed source line matching a generation marker and
either matching owner and name in model metadata (no types read)
or a literal symbol under the lexical owner in app model syntax.
Of 66 paired targets, 21 attributes and 20 associations match
metadata and 4 scopes match syntax. 17 miss name evidence and 4
lack the marker. The 45 are a screening ceiling only. A declaration
can be conditional, a generated method can be overridden, and
matching an attribute name says nothing about its cast or nilability.
Keep dynamic definitions unknown.

### 213. Indexed generator lookup

Run generator_lookup.rb. Start from the nominal owner and include
every indexed class whose object chain contains that owner. Check
the first method on each chain, including singleton lookup for
scopes. 44 targets have only the nominal class visible and one
association has descendants. All 45 retain the generated owner
in the index. Missing descendants, singleton overrides and late
prepend remain possible. This checks the producer lookup only.
It does not identify the returned object or prove its next dispatch.
Three unchanged passes end this route. Next separate downstream
requirements in the 121 partly paired targets.

### 214. Later checks on the same request

Run downstream_paths.rb. Match app, target and request index, retaining
every unpaid review key. Of 121 partial rows, 22 include another root
or unmatched gate. The remaining 99 have all external inputs covered
and later checks paired to a first check on the same request. There
are 257 unique checks. Maximum unpaid step (zero based) is 1 for
68 rows, 2 for 23, 3 for 4, 4 for 3 and 10 for 1. No origin family
alone exceeds 35. Test two-step paths across families. The first
call can return a different object, so no receiver class carries
forward by default.

### 215. Framework entry roles and separate interface candidates

Run entry_roles.rb. Among 271 unseen-call parameters the lexical
screen finds 3 actions, 20 job perform parameters, 19 on mailer
classes, 1 callback name, 0 route candidates, 91 view words and
137 unmatched. The five nonempty candidate roles sum to 134,
below 150 even allowing accidental name collisions. This is a
screen, not exhaustive recognition of framework entry points.

Direct non-safe sends on unreassigned named formals give 121/271
and 62/243 parameter-shape candidates, separately from the score.
Exclude rest, keyword rest, block parameters and reflective sends.
A conditional send need not be required on every path. These
183 candidates do not establish complete interfaces. The former
+284 sensitivity included propagation and is not a parameter count.

### 216. Two-step params union cost screen

Run params_union_cost.rb. The 88 requests have lengths 1/2/3/4
with frequencies 39/39/8/2. Two steps cover every gate for 68
targets (36 need step two), requiring 76 first and 37 second
checks before any per-alternative expansion. Over all requests,
granting even the first two checks and root contracts for free
adds 68 structural targets at fixed decisions, including downstream
effects. This grant covers 135 unpaid review keys and 3 unpaid
contracts. Separate paid checks already exceed this gain even
with one candidate per step. This rejects blanket per-candidate
review, not every subset or a future shared proof. External inputs
remain unknown. No finite union is assumed in the primary graph.

### 217. Identical call nodes across review keys

Run shared_calls.rb. Group within each app by Prism node identity.
1668 checks map to 1553 call nodes. Nine memo checks stay separate.
1450 nodes occur once, 94 twice, six three times and three four
times. All 103 repeated nodes agree on root key and selector prefix,
involving 98 targets. The 115 duplicate keys bound possible savings
over all occurrences. Identical text at different nodes does not
qualify. Neither node identity nor matching prefixes establish the
class on all invocations. Keep individual fees for the main score.

### 218. Identical nodes at fixed decisions

Run call_overlap.rb. Of the 73 paid reviews two are redundant under
hypothetical node sharing. One unpaid check shares a node and prefix
with paid evidence, but adds no target. Granting every repeated node
for free adds only 18 structural targets including propagation at
unchanged decisions. No savings are spent. Defer this route below
the 40-target threshold for the fixed selection.

### 219. Review-only barriers

Run review_roots.rb. Among the 120 additions if all checks were free
at fixed decisions, 67 depend only on paid receiver roots, 32 only
on structurally derived ones, one mixes these and 20 still require
other reviewed values upstream. Structural availability is not a
class proof. Only 29 need step zero alone. The other 91 have last
unpaid step 1/2/3/4/6 in 53/19/12/6/1 cases. No single root family
alone covers 40. Check how often the later steps can be explained
by the same return-preserving operation across different roots.

### 220. Retrospective on cross-root dispatch sharing

Run review_roots.rb again. Collect all selectors preceding unpaid
later steps per target. Of 91 rows, the most frequent prefix selector
appears in 13 and a single repeated selector covers at most six
complete prefix sets. A broad query-name list touches 21 and covers
eight. This is only a name screen. For example, select with a block
can materialize an array and where without arguments may return a
chain object. Neither preserves the receiver class in general.

Ten passes produced no score gain. Even perfect review evidence
alone adds 120 at fixed decisions. Return to the 249 complex-call
results still blocked after all reviews and external contracts.
Can argument and block syntax distinguish normal result producers
that do not depend on callback results from those that do? Measure
the whole-row ceiling before inspecting individual implementations.

### 221. Callback result screen at fixed decisions

Run callback_results.rb. Trace each remaining complex result stop
back to its own call node. Of 249 targets, 191 use inline blocks,
34 pass block arguments and 24 have no block. By outer syntax or
selector family, 103 other, 50 format, 31 potential block value,
25 safe navigation, 19 element mapping, 14 predicate or ordering,
four boolean and three receiver candidates. These are direct counts,
not propagation. A break with a value can change even the result of
a standard iterator. No category establishes lookup or a type.

### 222. Indexed bodies for the two largest callback groups

Run callback_bodies.rb. Among the 103 other targets, 49 lack a
syntactic receiver destination, 28 lack a matching indexed owner,
eight have opaque definitions, 13 have a single app definition by
indexed owner and five match a locked gem body and line. Defer the
18 body candidates. All 50 format targets match locked definitions.
Lookup remains conditional. In particular the selected response
callback may supply the normal result, independent of the return of
the outer registration block.

### 223. Selected responses versus registration results

Run response_arms.rb. In 50 pinned format targets, 22 have only
render tails and 11 mix standard response tails (render, head,
redirect_to). Nine more include bare or empty registrations with
no other tail outside that list. Eight include other expressions
or sends. These are syntactic tails only. For example, selecting
a bare HTML arm can yield nil even when a JSON arm renders a value.
The return of the outer registration block cannot represent both.
A selected callback can also exit early. Keep unknown. Three passes
without gain end the complex-call route. Next examine whether
parameter-shape stops can share evidence from defaults and explicit
actuals without assuming that a default is always used.

### 224. Default and actual agreement

Run default_agreement.rb. Of 217 remaining parameter-shape stops,
148 have no default. For the 69 with defaults, indexed method bodies
contain no same-name call for 21, no accepted layout for eight and
only omitted bindings for 17. Among the 23 with explicit actuals,
22 have at least one unknown expression and one has unequal literal
classes. Zero agree throughout. Same-name calls can include unrelated
destinations. Even a matching default and actual do not prove coverage
of callers. Defer the 23 direct candidates.

### 225. Alternative unit ceilings for the 1734 direct stops

Run unit_ceiling.rb. The earlier 3433 ceiling removed dependencies,
without supplying concrete receiver classes. As a separate sensitivity
grant all facts except the 1734 direct stops from pass 210 and the
667 reviewed rows outside them. Ignore overlapping checks on 231
rows, favoring the proposed units. Disjoint review sets give a
minimum cost curve. For each prefix of descending unit widths use
the remaining budget on that curve. The last scenario spends four
decisions to waive every review, without asserting this is feasible.
N is a lower bound on decisions to reach 3541 under each relaxation.

| Unit | Groups | Direct top 393 | Ceiling | N | Four-decision ceiling | N |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Slot | 1734 | 393 | 1930 | 2004 | 2589 | 1345 |
| Signature | 1290 | 837 | 2374 | 1560 | 3033 | 901 |
| Highest indexed participating ancestor with same name and mode | 1288 | 839 | 2376 | 1558 | 3035 | 899 |
| All signatures per owner | 534 | 1593 | 3130 | 804 | 3789 | 193 |

Fields stay individual. The owner scenario includes nonpublic methods
and modules, so it overstates a public-surface grant. External contracts
are free already and cannot remove these stops. No decision unit or
review cost has changed in the primary measurement.

### 226. Minimum review relief under the owner grant

Run owner_waivers.rb. Reserve four decisions for hypothetical
application premises. For each possible number of owner or field
units, give the widest units first. Ignore review obligations on
the direct stops. Of the remaining reviewed targets needed to reach
3541, subtract the number affordable with the residual budget.
At least this many targets must benefit from a waived check.
Separately subtract the residual budget from the minimum fee cost
of the needed targets. Minimize each bound over the budget splits.

The 1734-stop relaxation needs relief on at least 415 targets and
478 checks. Include previously paid direct stops too and there are
1887 nonmissing stops, 561 units and 649 disjoint-from-stop reviewed
targets. The corresponding minima are 424 targets and 503 checks.
Even the all-waived ceiling drops to 3762 (N at least 213). These
are necessary conditions only. The four premises are not adopted.

### 227. Keep all overlapping review obligations

Run overlap_floor.rb. In the hypothetical all-signatures-per-owner
scenario, require direct reviews even for the 249 targets that also
have a stop. Of 1887 stops, 1638 have no direct review. If x of
these 1638 are omitted, at most 393 - x reviewed targets may be
omitted. At least 505 + x of the 898 must therefore be covered.
Bound owner units from below using both 1494 total required stops
and 1638 - x required review-free stops. Reserve four decisions.
Use the remaining budget on the disjoint review cost curve. Across
all x the lower bounds are 611 targets benefiting from waivers
and 739 waived checks. These bounds only apply if bundled signatures
do not themselves replace required reviews. Retire the alternative
accounting experiment after three unchanged passes.

### 228. Single memo stores at method exits

Run memo_pairs.rb. Of 61 remaining complex field stores, eight lack
a unique lexical write and 18 have another write form. Of 35 unique
or-writes, 29 are the exact method tail and also have an unresolved
memoization result. These 29 pair 58 distinct targets. RHS families
are 13 chains, ten constructors, two calls with blocks and four other
expressions. Stored truthy values bypass the RHS. Test whether a
complete field contract can instead supply the normal expression
result while preserving every field and dispatch obligation.

### 229. Ceiling on independent memo results

Run memo_bound.rb. At the current selection 39 eligible targets
have only memoization as a stop category. Three are paid. Grant
all 39 outright, even without a field contract. Closure adds 36
targets and no further consumers. Thus explaining the expression
result alone cannot reach 40 at fixed decisions. This differs from
also resolving the field itself. Defer this direction.

### 230. Retrospective on memo results and field coverage

Run memo_bound.rb with both grants. Supplying every complex-store
field gives 62 additional targets, including one downstream. Granting
both the fields and memo results gives 98, still only one downstream.
The two gains add exactly at fixed decisions. There is no further
interaction here. This overcounts any proof limited to the 29 pairs.

Ten passes left the score unchanged. Owner-level assumptions still
need at least 739 waived checks under the retained review model.
Stop studying memoization. Next ask which shared producer contracts
can remove several independent blockers on the same normal result,
including direct stops and review obligations together. Start with
the 249 overlapping targets and distinguish evidence concerning the
same expression from unrelated branches or arguments.

### 231. Overlap by missing expression root

Run root_overlap.rb. Assert one receiver stop per missing request
root. Among 249 overlapping targets, 201 have exactly one request
whose root is absent (91 sends, 45 locals, 23 literal expressions,
22 constants and 20 other expressions). Eleven have several such
requests and nine also have a request with a known key. Another
28 have unavailable projected inputs without a missing request root.
Pairing links an input to its own check, not to every exit. Neither
a shared proof nor a receiver class follows from syntax alone.

### 232. Inner sends missing a producer

Run missing_sends.rb. Among 91 single-request targets, 57 have
a lookup chain but no indexed definition, 15 a block, 12 a name
mismatch, three opaque entries, two safe navigation and two no
chain. Nine multi-request targets add three missing definitions,
three name mismatches, two safe and one block. A missing entry is
not evidence of an impossible call. Inspect lexical resolution and
framework injection for the 60 missing targets.

### 233. Source dominators and the 90 percent target

Run source_dominators.rb. Connect a super-source to each forced row.
Intersect dominator sets over reachable predecessors until stable.
Independently replay single decisions with all inputs required.
The 20 largest strict downstream counts agree with AND replay:
external 58,49,23,22,15,15,14,12,12,11,10,9, result 9, parameter 9,
external 8,8,7, field 7, external 6 and parameter 6.

Each forced target has a direct source edge with no intermediate
vertex. Cutting that target pays for it and excludes it from the
derived count. Of 3934 targets, 11 are excluded and 1887 directly
forced. Thus no finite decision count can derive 3541 on this graph.
Even ignoring cycles and all remaining costs the ceiling is 2036.
If a paid target counted as covered instead, even granting the 11
missing ones, the disjoint direct paths alone require at least
1887 - 393 = 1494 cuts. That is a different, relaxed objective.

### 234. Definition tables in the fixed test environment

A is the post-eager-load stability premise, one paid decision per
app. After eager loading, no definition is added or replaced.
Same-text reload invariance separately treats reloading unchanged
source as producing identical definitions. Neither covers another
environment. Keep unbounded dynamic effects unknown.

Run eager_probe.rb via the usual Rails runner and sigfactory boot
preload only inside the disposable offline test environment. The
four existing frozen sigfactory benchmark bundles were reused
read-only with a fresh app copy, no host credentials or external
network, test environment unchanged. Check the Reflect.eager_load
fallback warning separately. The first Lobsters copy omitted its
extras directory and failed before eager load. Recopying the fixed
extras resolved that setup error. No final eager load stopped.

Run definition_inventory.rb with scratch directory and gem directory
pairs. The local out/candidates.json is private. Counts below are
potential sites, not executed events. Deferred counts include sites
in methods and blocks, including blocks that may already have run.
Unloaded files are candidates based on loaded features, not proof
of future execution. A file loaded via load can be overcounted.
Hooks count registrations for names without loaded objects.

| App | Modules | Deferred | Late app | Late gem | Pending hooks | Rails.env | Env files | Gem groups | Parse/read gaps |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Writebook | 8080 | 2273 | 2 | 4162 | 67 | 80 | 3 | 3 | 2 |
| Campfire | 8157 | 2343 | 5 | 3999 | 69 | 81 | 4 | 3 | 2 |
| CodeTriage | 11364 | 3207 | 11 | 3586 | 26 | 103 | 3 | 3 | 9 |
| Lobsters | 9641 | 2633 | 18 | 3900 | 33 | 101 | 3 | 1 | 25 |

Run eager_score.rb with root, fixed project and scratch triples.
Of 898 targets, 882 have unknown receivers, zero have multiple
visible destinations among finite candidates, 11 lack usable source
and five match a pinned body and shape. All four apps have unscoped
late-definition and unreadable candidates. Without proven disjoint
scope, conservatively retain both risks for all five. Zero waivers.
With PaidLimits.measure reserved: 4, the fixed budget gives 343+949,
1020 without action returns, 259 product untyped. Decisions are
172 slots, 144 external, 73 reviews, four premises. Without A the
same counts are 343+953, 1024 and 262. Direct-stop ceiling remains
2036. The review-only ceiling is 3036+389+4=3429.

### 235. Candidate elimination and logical guard sites

Run guard_table.rb. Use the full eligible table and a conditional
candidate language of one nominal class or boolean with optional nil.
Propagate literal evidence through identity links, never from a
receiver to its call result. Repeatedly delete unsupported candidates,
conflicting known alternatives and users of deleted sources. This is
a restricted language. A conflict need not rule out a broader union.
Keep existing graph premises including complete writes and callers.
No external contract, test observation or product type seeds a class.

The four tables stabilize after 3,3,3,4 deletion passes. 3133 rows
drop and 790 remain. Of those, 408 have 525 unknown incoming edges.
Under one all-path logical guard per target, each independently
unknown boundary must be checked to retain its own candidate. One
guard there suffices for its incoming alternatives. Thus 408 are
necessary and sufficient in this model. This is not a physical
insertion count or a guarantee that checks pass. Supporting a field
may require guarding several writes. No checks are installed.
Support including the guarded row: 366 reach one, 26 two, ten three,
five four and one six. Union 448, leaving 342 outside guard reach.
Guards do not prove dispatch. No guarded type enters the score.

### 236. Checkpoint and nil-only sensitivity

Run guard_overlap.rb with the fixed projects and use the current
product inventory for cohort masks only after choosing candidates.
All counts are conditional. The separate interface screen remains
183 and contributes zero to these columns.

| Metric | Without A | A | A and B |
| --- | ---: | ---: | ---: |
| Decisions | 393 | 393 | 393 |
| Definition premises included | 0 | 4 | 4 |
| Derived | 1296 | 1292 | 1292 |
| Excluding action results | 1024 | 1020 | 1020 |
| Product untyped | 262 | 259 | 259 |
| Logical guard sites proposed | 0 | 0 | 408 |
| Guard-supported outside derived | 0 | 0 | 298 |

Of 448 guard-supported candidates, 150 overlap A. Reject all 272
nil-only guards and their dependents. The remaining 136 guards
cover 191 open inputs and support 146 targets (120 singleton, nine
pairs, three triples, four quadruples, with overlaps). 123 are outside
A, including 120 excluding actions and 50 product untyped. These
hypotheses may reject valid values. No runtime change was made.
Without A retains the largest score. Next measure the same guard
support against that baseline and isolate choices that only test
the object returned by a call without assuming dispatch.

### 237. One result check without dispatch evidence

Run result_guards.rb. Against the no-A selection, consider non-nil-only
guard hypotheses over built-in scalar types at unique lexical method
definitions. Require one normal tail without explicit returns or
method-level rescue. Checking the value of the whole tail once would
not require inferring the called implementation. Of 56 candidates,
53 lie outside the 1296, 52 outside after excluding action returns and
16 outside on product untyped. No downstream claim is made. A guard
can reject a legitimate return and must not be treated as evidence
about existing executions. No source was instrumented.

### 238. Static normal arms at guard candidates

Run normal_arms.rb. Model unknown truthy values separately from
nil and false. For AND only the falsey left side can reach the
result directly. For OR only the truthy left side can. Consider
omitted alternatives nil. Of the 56 tail candidates, 17 AND,
eight OR and 31 conditional tails all retain a possible unknown.
No check can be removed by this syntax screen. In particular,
a boolean-looking AND need not exclude nil.

### 239. Rejection risk in the proposed result checks

Run guard_rejections.rb. All 17 AND candidates exclude nil even
though a left-side nil can reach the result under unknown input.
For the eight OR and 31 conditional tails check both falsey tags
on the full expression. Another nine exclude possible nil only,
five false only and 17 both. Thus 48 of 56 have potential falsey
gaps. The other eight still have unknown truthy alternatives.
These are conservative risks, not observed failures. After three
unchanged passes retire scalar tail checks. Next ask how much
guard pressure comes from restricting the candidate language
rather than independent missing evidence.

### 240. Candidate width retrospective

Run guard_width.rb. With the same seeds and all sources required,
allow two nominal alternatives besides optional nil, then three,
then unrestricted finite unions of observed source tags. All three
give 793 candidates, 409 logical checks and 449 supported targets,
including the same 272 nil-only guards. Only three more candidates
survive than at width one. The main score remains 1296 without A,
1292 with A. The 344 outside guard reach still depend on structural
premises and are not a new score. The unrestricted language cannot
invent an anchor on an unresolved cycle or external input. Next
separate directly unanchored producers from users eliminated because
a different input has no candidate. Keep unknown values explicit.

### 241. Missing evidence after unrestricted finite unions

Run missing_anchors.rb. Among 3130 deletions, 3047 never acquired
a value tag. Of these, 2591 have no in-table identity input, 96
have both an unanchored input and a leak, and 360 only unanchored
dependencies. The largest root groups are call results (473),
external contracts (429) and missing callers (271). Another 69 have
a tag and a directly unanchored input. Their removal cascades to
14 more. Only this last group of 83 can benefit from testing unknown
incoming values against a tag already visible at the destination.

### 242. Guards at partially anchored joins

Run join_guards.rb. In a separate B scenario, treat each unanchored
input to an anchored target as a leak there. Do not infer a type for
the input itself. The 83 extra candidates require 70 extra logical
guards on 107 incoming obligations. One downstream target has its
own leak. Support sizes among the 70 are 55 singles, 11 pairs, two
triples, one four and one five. The whole scenario has 479 guards
on 633 obligations and 532 supported candidates. Only 25 of the
83 are outside the no-A score (25 excluding actions, nine product
untyped). Excluding dependence on nil-only checks leaves 16 new
checks and 19 candidates, of which six are outside the baseline
(six excluding actions, two product untyped). Defer this scenario.

### 243. Core return hypotheses on unanchored sends

Run core_hypotheses.rb. For each benchmark use the core declarations
of its existing locked RBS package (4.3.0). Among 473 unanchored
call-result targets require agreement on one scalar tag across all
terminal selectors and all explicit instance method overloads read
under those names. Reject aliases and absent names. This is a screen
only. Readers, inheritance and application overrides are not resolved.
14 boolean and seven string candidates survive. Of those, 13 boolean
and seven string are outside the no-A score. No contract is assumed
true, no dispatch is waived and no guard is installed. Defer at 20.

### 244. External roots by definition tail

Run external_tails.rb. Of the 429 external-only unanchored targets,
388 already contribute to the no-A score. Locked gem bodies end
in a send for 139 (8 outside), local for 53 (1), branch for 44
(3), literal for five (0), field for one (1), other control for
one (0) and include explicit returns for 25 (1). Other screens:
64 unmatched (10), 44 mixed (7), 29 generated (3), 24 app (7).
Even a literal tail requires normal exit and dispatch evidence.
The 41 outside targets bound direct additions, but existing
contracts may also account for many of the 146 paid external keys.

### 245. Paid contracts at external roots

Run paid_external_roots.rb. Of 146 paid external keys, 119 support
the 388 derived external-only targets and 27 serve other needs.
39 targets use multiple keys. 64 keys have one direct user here.
The three largest reach 67, 46 and 42 (before deduplication).
Send and local tails account for 25 and six keys with 165 and 82
uses. These counts are incidences, not independent gains.

### 246. High-fanout response wrappers

Run common_responses.rb. All three external keys with at least
40 users are pinned ActionController instrumentation wrappers
containing super (two redirects and one render). Their 155 uses
collapse to 131 distinct already covered targets, 127 requiring
only these external keys. Just five of 131 remain outside action
results and three are product untyped. Redirect needs status and
wrapper preservation. Render depends on the inner implementation
and execution of its block. No automatic contract follows. Retire
this direction after three unchanged passes. Next separate incoming
parameter sources by whether existing entry code already enforces
a positive class check before every use.

### 247. Existing class checks on named formals

Run entry_checks.rb. In unique indexed definitions, 28 eligible
parameters have a direct named class test outside nested scopes.
One has a leading reject-on-mismatch pattern, 27 do not. This is
syntax only. In particular a conditional return can accept other
types and neither the class test nor raise is dispatch-certified.
Even granting all 28 at fixed decisions adds 28 including downstream
targets. Defer below 40.

### 248. Model names as guard hypotheses

Run model_parameters.rb with input, fixed project and eager scratch
directory triples. On the 3130 unanchored or deleted rows, 276
required parameters have a unique model file basename matching the
parameter and a direct model declaration matching that basename.
This is a lexical screen only. In the eager test snapshot, 150 have
at least one direct use and visible entries for all such selectors,
111 have no qualifying use and 15 have lookup gaps. The respective
outside counts are 111, 83 and 12 under either selection. Snapshot
evidence belongs to the A sensitivity only. No-A sees 206 outside
by spelling alone. A matching name may denote an ID or a test double.
No nominal type is derived and no lookup fee is waived.

### 249. Look for incompatible actuals

Run model_actuals.rb on the same triples. Search same-name sends
including new for initialize. Of 150 visible-use hypotheses, 93
have only accepted layouts, 12 partial matches, four unsupported
and 41 no site. Outside A these are 56, 10, four and 41. No matched
expression is a direct nil or other recognized literal. All matched
values remain unknown. This negative screen neither identifies actual
destinations nor establishes that entry checks will pass.

### 250. Entry guard support retrospective

Run entry_support.rb. This is an independent A+B sensitivity. Seed
only outside-A formals. Traverse identity edges when every input
comes from checked values. Exclude gates, literal alternatives,
unknown inputs and unsupported cycles. A join can require multiple
guards. All results depend on successful checks and the existing
transfer assumptions. Class names and use sites are only hypotheses.

56 logical entry checks in the fully layout-matched subset support
63 targets, 60 outside A (60 excluding actions, 11 product untyped).
47 support only themselves and nine reach two. With all 111 checks
the respective counts are 133 and 115 (115, 20). Support widths
1/2/3/4/5 occur 93/15/1/1/1 times. Either scenario adds only four
downstream targets outside A beyond checked inputs. Do not combine
with other guard scenarios. Ten passes leave the main score unchanged.
Retire model-name hypotheses. Next distinguish direct source stops
that are independent of a method's normal result because the
corresponding path exits abnormally, keeping local rescue paths.

### 251. Abrupt-exit ceiling at the unchanged selection

Run abrupt_ceiling.rb. Count even qualified raise/fail calls and
nonterminal occurrences. Of 92 method results, 19 include recovery
or ensure syntax, and 73 do not. Granting complete results at the
current selection adds at most 17 and 58 respectively (75 together,
two downstream). Keep recovery separate. No nonreturn premise
follows from the spelling of a call.

### 252. Abrupt calls at actual stopped inputs

Run abrupt_inputs.rb. Match an external-call stop to its innermost
origin node. In 73 eligible results without rescue or ensure, 47
lack a matched blocking call, four have no alternative result, three
retain another stop and 19 retain alternatives without direct stops.
Deleting just matched exception edges with an alternative would add
16 including downstream at fixed decisions. This is conditional on
Kernel lookup and nonreturn. Keep the primary graph unchanged and
defer below 40. Exclude initializer results throughout.

### 253. Conditional paid value anchors

Run paid_guards.rb. Compare unrestricted unions on both sides at
the same 393 choices without A. Treat each selected slot or external
value contract as an opaque checkable type for sensitivity only.
Never use a review token as a type. Exclude both paid and derived
slots from the outside count. Logical checks fall from 409 to 339,
open inputs from 526 to 439. Outside support grows from 282 to 327
(45 gained, zero lost). 44 checks participate in those gains.
These symbols establish neither actual classes nor safe guards.

### 254. Separate paid origins

paid_guards.rb also replays slots alone and external contracts alone.
The output key gives membership in these two runs, a sole symbolic
type and a local leak. Of 45 additions, 14 reproduce with slots alone
(10 sole symbols), 31 with contracts alone (25 sole symbols), with no
overlap. 44 have local leaks. The remaining downstream result needs
a union. Defer sole symbols (35 below 40), without assuming a symbol
can be translated to a class test.

### 255. Shared guard boundaries

Run guard_boundaries.rb on the original single nominal candidate table.
Assume one check on each method's normal completion (including early
returns) and one at each parameter entry after binding. Exceptions
must propagate unchanged. 439 result inputs reduce to 356 boundaries,
33 parameter inputs to 23. Keep 53 field inputs separate because a
read may intervene between writes. Thus 525 input obligations become
432 in this placement model, versus 408 ideal logical slots. These
are graph inputs, not distinct syntax positions. 59 method/parameter
slots merge inputs, 34 of them nil-only. No wrapper or guard installed.

### 256. Boundaries needed outside the no-A replay

Run guard_withdrawal.rb. Exclude paid slots as well as derived slots.
Withdrawing 272 nil-only hypotheses removes 302 supported targets
including 161 outside. Retain 146 including 120 outside. Restricting
checks to those reaching these 120 leaves 118 logical slots, all
outside, covering 163 inputs with 136 modeled placements. This 136
is distinct from the 136 logical guards before restricting reach.
Reject a join if any required guard was withdrawn. No re-anchoring.

### 257. Reverse unresolved transfers

Run reverse_boundaries.rb. Follow open results and parameters backwards
through a unique unchanged open source, allowing intermediate fields.
Exclude cycles, transformations and alternative values. At the unchanged
393 choices, 66 upstream boundaries have 66 downstream slots, 65 with
all intervening review gates paid. Ten groups contain both a parameter
and result. None reaches two downstream slots. The root may itself be
a join or unknown and needs independent evidence on every path. Do not
credit the root or any downstream type.

### 258. One unresolved contributor at joins

The default report now ignores other structurally available inputs
when finding the unique unresolved source. Use report(data,joins: false)
for 257. This relaxation gives 83 roots with one follower each, 77
with cleared gates and 12 mixed groups. The 17 additional targets
fall below 40. Availability does not prove compatibility at joins.

### 259. Name uniqueness in the eager snapshot

Run definition_names.rb with the eager_score triples. Count entries
across both instance and singleton tables without narrowing receivers.
Of 898 slots, nine lack count alignment, 19 have an absent name,
808 have a collision and 62 have one entry per requested name.
Only 27 of these 62 have exclusively gem paths. A single recorded
entry cannot establish reachability. For instance an unrelated receiver
can implement the name via method_missing. Retain all unknowns and
waive no review. Defer the gem-only subset below 40.

### 260. Source location collisions

In definition_names.rb, ten of 808 collisions reduce to one recorded
path, line and original name per requested name. The other 798 do not.
Closures generated from the same line can capture different classes
or values, so equality is not dispatch proof. Defer below 40.
Rounds 251-260 left the score unchanged. Transfer sharing and name
uniqueness have little reach. Next separate the impact of review costs
from that of missing value inputs on the unresolved population.

### 261. Partition the gap at fixed decisions

Run gap_partition.rb with current audit projects. In eight structural
replays grant unpaid reviews R, unpaid external contracts E and/or
remove non-token stops S while retaining all other conjuncts. Counts
are disjoint minimal relaxation sets, not verified types. In order
all / excluding actions / current untyped, R 120/118/59, E 50/50/15,
S 1558/1478/613, RE 296/285/92, RS 379/363/177, ES 14/14/9,
RES 31/30/13. Residual 5/4/3, missing 11/11/1, paid targets
174/172/86 and baseline 1296/1024/262 complete 3934/3549/1330.
Even granting R and E together adds only 466 at this fixed selection.

### 262. Trace stops beyond scored targets

Run stop_ancestry.rb on the S-only partition. Follow every unknown
dependency including unscored fields. Output triples are local stop,
downstream only, total. Of 1558 targets, complex call alone blocks
277 (264 local), no visible call 252, parameter shape 231, external
call 151, local binding 111, expression 85, unknown value 79,
complex store 62, container 60, external constructor 46, memoization
36, control flow 23, argument shape 16 and no visible write 2.
Mixed causes account for 127. The largest untyped group is parameter
shape (120). Do not assume that removing stops establishes a type.

### 263. Complex-only propagation by callback family

Run complex_ancestry.rb. Include all dependency roots for each of the
277 slots, unlike the result-only screen in 221. Other blocks 111,
format 52, block value 35, elements 28, safe navigation 27, predicate
16, boolean 4, receiver 3, mixed 1. Counts are ceilings for removing
these stops. No name alone identifies the implementation.

### 264. Receiver evidence for residual blocks

The second histogram of complex_ancestry.rb splits 111 by the
receiver form required at every contributing stop. Call results 47,
implicit or explicit self 42, constants 17, fields 3, locals 2.
A bare word parsed as a call requires result evidence even when it
looks like a local. Self is not necessarily the lexical owner.

### 265. Repeated block shapes and recorded names

Set EAGER_DIRS to the path-separated eager probe directories in
pair order. Of 47 call-result receivers, five have one recorded
definition per name and 42 have collisions. For self the split is
29 and 13. Within each app, grouping by the set of names and block
node kinds gives 23 singles, 12 pairs, seven triples, four groups
of four and one of five. Even this ignores argument shape, actual
dispatch and block exits. Defer the 34 single-entry cases. No credit.

### 266. Ancestor entries without visible callers

Run ancestor_entries.rb with the eager triples. For the 252 slots
blocked only by unseen calls, search strictly after the lexical owner
on the appropriate recorded chain. 208 have no recorded ancestor
definition of the name, 35 reach gem paths and nine opaque entries.
Defer the 35. An overriding method can accept extra parameters, and
a same-name ancestor establishes neither callers nor argument types.

### 267. ERB helper lookup witnesses

Run view_ancestors.rb with eager triples. Of 252 targets, 178 have
no indexed match, eight fail shape or uniqueness and 19 only match
explicit non-self receivers. 47 match compatible implicit/self calls
and an owner in a named Helper, Helpers or ActionView::Base chain.
All 47 match only the defining owner, none through a different named
helper in this screen. Actual forms are 17 field reads, 16 calls,
ten mixed, two locals and two symbols. Matching a helper's own name
does not show installation in the concrete (possibly anonymous) view
context or exhaustive caller coverage. No templates executed.

### 268. Binding origins after fixed decisions

Run binding_origins.rb. Of 231 parameter-shape-only targets including
dependents, 16 rest, 12 keyword rest and five block targets have
packaging constraints. Defer these 33. Required 123, nil default 25,
other indexed literal defaults 40 and expression defaults ten.
Defaults only describe omitted arguments. Do not constrain explicit
values without independent evidence or a separately reported guard.

Of 40, 17 direct Array/Hash defaults plus one dependent lack element
or entry types. That leaves 21 scalar entry checks and one structural
dependent at most, including 15 boolean defaults. Even accepting both
booleans may reject an intentional nil. Defer this sub-40 screen.

### 269. Independent required argument positions

Run partial_formals.rb. Among 123 targets, 111 have no syntactic
direct destination in indexed bodies, one lacks a matching position
and 11 can isolate a position at every direct occurrence despite a
rejected full layout. Six of the 11 encounter unresolved positions
when widened to same-name calls. Across all 123, 56 have no name
match, eight no usable position, 25 partial coverage, 24 full layouts
and ten complete position-only matches. A leading positional before
a splat can be identified, but a later splat in keywords may override
an earlier pair. Neither direct syntax nor same names prove dispatch.
Defer the 11. These are structural ceilings, including dependents.

### 270. Common nominal guard hypotheses from uses

Run protocol_guards.rb with eager triples. For unresolved unpaid
parameters with ordinary prefix sends and no explicit nominal tests,
intersect the recorded ordinary-class masks. Of 247 profiles, 30
have one recorded class and 25 share a non-root class. Another 170
share only modules after excluding Kernel and 22 neither. Granting
the first 55 complete parameter rows would reach only two additional
targets. Unknown receivers remain possible in every group. A common
ancestor need not implement the requested names, and method_missing
may serve entirely different receivers. No assumption or check added.

Rounds 261-270 left the gap at 2245. Neither recovering individual
argument positions nor guarding common receiver classes gives broad
propagation. Next screen common modules for actual method definitions,
excluding incidental shared ancestors.

### 271. Check shared module providers

The same report now checks recorded definitions on the common modules.
Of 170 module-only profiles, 168 have no recorded provider of any
requested name among the shared modules. One covers some names and
one has a single module covering all names. Even this does not prove
dispatch because an earlier ancestor can override the implementation.
Defer below 40.

### 272. Joint external and review dependencies

Run paired_evidence.rb. For the 296 RE-only targets, compare every
unpaid review path's receiver root with all unpaid contract tokens.
Three involve memo checks, ten have no direct overlap, 24 partial
overlap, 99 complete overlap with multi-step paths, 15 multiple
single-step reviews and 145 one review and one matching receiver
contract. For the 145 the contract describes the input to the send,
not its result. A shared dependency does not waive either cost.

### 273. Contract reuse versus review reuse

Set EAGER_DIRS as in 265. Across 145 pair targets there are 75
distinct app-local external tokens (48 singletons, maximum 16) and
141 review tokens. Eager owner/name lookup with original-name match
records gem paths for 128 targets, other paths for 15 and leaves two
unknown. Paths alone do not establish a version or result type.

### 274. Locked gem bodies for paired gaps

Run paired_bodies.rb with EAGER_DIRS as in 265. Match locked paths,
owner, name, unique definition and line. Of 128 targets (66 contracts),
51 match (13 contracts). 45 end in field ||= (eight contracts), four
in calls and two in control expressions. Among 77 misses, 62 have a
call starting at the reported line, one a same-name def and 14 neither.
A call at a source location is not necessarily a method generator.
A memoized result also needs all existing field values accounted for.

### 275. Recorded call-line families

The same locked-body report splits 62 call-line misses by syntax.
Generated attribute batching 23, association batching seven, proc 15,
delegate 11 and accessors six (three module and three ordinary).
All are below 40 individually. The generation site may serve many
methods with distinct results. Preserve unknown for every such site.

### 276. Memoized gem results and existing values

For the 45 memoized targets, inspect the RHS tail through a plain
begin and scan the same file for other writes of that field name.
42 targets (six contracts) end in new and all have competing syntax.
Three (two contracts) end in another call without a second syntactic
write in the file. Neither file-local absence nor name equality
establishes receiver identity. Existing truthy values bypass new.

### 277. Reset versus alternative memo values

The second part of the memo key now lists alternative write shapes.
23 targets (three contracts) have only literal nil/false resets in
the file and 19 (three contracts) have conditional assignments.
Neither crosses 40. A reset forces re-evaluation on the next read but
does not rule out outside writes, dynamic setters or custom new.
Defer both without granting any contracts.

### 278. Prefix collisions in chained reviews

Run chain_prefixes.rb. For the 99 multi-step targets, 257 distinct
unpaid review tokens have 171 distinct app, root contract and message
prefix keys. 58 targets have at least one repeated key, 45 have only
repeated keys. The 86 duplicate occurrences split 44/39/3 at depths
one/two/three. This ignores arguments, receiver identity and lookup.
No reviews are merged. A repeated key still needs independent evidence.

### 279. Repeated syntax versus shared source nodes

Run prefix_sites.rb. All 257 review tokens align to call nodes.
Requiring identical slices through each prefix (including arguments)
in addition to the same app, root and messages leaves 223 groups,
12 targets with every review repeated. Independently grouping by app
and Prism call object gives 250 sites, seven duplicate tokens, six
targets with every review repeated. An expression evaluated in two
contexts can have different receivers. Neither screen changes fees.

### 280. Review identity across all direct targets

The first histogram from prefix_sites.rb now covers all 898 direct
targets. 1673 distinct app-local review tokens map to 1558 groups
including five unmatched tokens kept separately. 82 targets have
only repeated sites. Of the paid reviews, only two occurrences are
beyond the first paid token at their site. Preserve all charges.

Rounds 271-280 left the gap at 2245. Even identical source sites
provide little room among the paid decisions. Next measure which
unpaid reviews remain after the value inputs are structurally known,
and whether their actual results can be guarded without relying on
dispatch. Keep guarded hypotheses outside the score.

### 281. Guard hypotheses when only reviews are missing

Run review_guards.rb. Of 120 R-only slots, 113 directly need a
review. Four results have a retained non-nil-only built-in hypothesis
and single-exit syntax, three other results and one parameter have
other guard hypotheses, four results only nil. 101 direct and seven
downstream targets have no surviving candidate. These counts do not
waive reviews or establish that a guard accepts every valid value.

### 282. Reverse guard hypotheses at joins

Run reverse_guards.rb. Copy the union of literal evidence across
each undirected value-transfer component for hypotheses only. Keep
leaks and forward support unchanged. Outside paid and derived slots,
55 newly supported slots require 53 participating checks. 40 are
nil-only. One previously supported slot is lost at nominal width one,
none with unrestricted unions. Only 15 non-nil-only additions remain.
A nil fallback is compatible with a non-nil input and cannot justify
rejecting that input. No actual checks or new derivations.

### 283. Components lacking even optimistic type evidence

Run anchor_components.rb. Credit every structurally known slot,
including the fixed paid decisions, as if it had a checkable type.
Also credit any exact literal and allow bidirectional propagation
through all joins and shared external value tokens, never through
a receiver-to-result conversion. Exclude missing targets. Even so
2052 slots in 1890 components lack a seed (1760 singles, 103 pairs,
22 triples, five fours). At most 393 slots can remain outside the
goal. The fixed 174 paid targets already consume 174 of these, so
at least 1890 - (393 - 174) = 1671 components need new evidence.
This bounds components touched, not decisions. A single new rule
could touch many components. Giving even all 393 omissions to these
components still requires touching 1497. No check or type is granted.

### 284. Missing evidence for singleton components

Run singleton_inputs.rb with current audit projects. Classify first,
then mask. Of 1760 isolated slots (1677 excluding action results,
698 currently untyped), 368 need send results, 212 complex calls,
208 unseen callers, 189 parameter layouts, 148 receivers, 102 mixed
inputs and 92 external calls. Smaller groups are local binding 67,
unknown actual 58, expression 58, store 57, container 49, external
constructor 35, memoization 34, contract 31, unavailable 23, control
flow 17 and argument shape 12. The four call categories span 820
slots. A singleton can still have a dependency on a receiver, since
the result is not a transfer of the receiver value.

### 285. Terminal names across isolated call categories

Run singleton_sends.rb. Recover all terminal names from projected
receiver requests or innermost stop expressions. 791 slots have one
name (350 send results, 211 complex, 144 receiver, 86 external),
29 have several. Across apps the 791 use 285 names, 185 occurring
once. Top 1/10/50/100 names cover 39/244/495/606 slots. 42 names
span multiple categories and account for 333 slots. These are
lexical counts. Neither block semantics nor dispatch is inferred.

### 286. Unions of explicit core returns on singleton sends

Run singleton_unions.rb. In the 820 isolated call targets, at least
one terminal name is absent from the locked core instance declaration
index for 459. Another 328 are unknown or outside the scalar screen.
18 admit one scalar, eight more admit scalar unions and seven more
allow nil. Retain aliases as unknown. Even all 33 fall below 40.
This is only a hypothesis for B. Neither contract truth nor dispatch
is assumed, and an override could return an unrelated value.

### 287. Adjacent return notes for names missing from core

Run return_notes.rb. Scan application app/lib and pinned gem lib
Ruby sources for contiguous comments above explicit definitions.
Accept YARD bracketed returns and inline signature arrows as lexical
hints only. Of 459 targets with names missing from core, 93 have
at least one annotated definition for every terminal name, all gem
matches. Ten have partial coverage and 356 none. Zero read/parse
failures in this filtered pass. A same-name definition may belong
to an unrelated class or tooling gem. No type or dispatch credit.

### 288. Loaded definitions versus adjacent annotations

Set EAGER_DIRS as in 265 for return_notes.rb. Match file, line and
original name across both instance and singleton entries. For 39 of
93 targets at least one terminal name has no matching annotated entry.
For 54 every name has a match but at least one also has an unmatched
entry. Zero have complete coverage. Unknown dispatch and stale
annotations remain possible even for an exact source match.

### 289. Scalar hints in loaded return notes

The same eager run now also groups matched notes by the scalar set
used in 286, normalizing YARD Boolean to bool. Of 54 partial-coverage
targets, 29 have unsupported annotations and 25 agree on one scalar
among the matching notes. Unmatched implementations remain unknown.
Defer below 40 after three unchanged rounds. No guards installed.

### 290. Name and use hypotheses on isolated parameters

Run singleton_names.rb with eager triples. On the fixed no-A
selection, screen 208 unseen-call and 189 parameter-shape slots
against all named classes in the eager snapshot. 168 lack a matching
basename, 124 lack screened sends, 32 have no matching visible
implementation for all sends, 11 have several. 41 have one name and
visible uses, 21 have one visible candidate among multiple names.
These 62 are B hypotheses with snapshot evidence only. An opaque
method could hide another candidate. No class set is proved finite.

Rounds 281-290 left 2245 to go. Optimistic transfers still leave
1760 singleton slots. Of 820 isolated call slots, core and note
screens give 33 and 25 hypotheses respectively. The 62 parameter
hypotheses above merit checking argument shapes and overlap with
the existing model-name screen before extending the approach.

### 291. Layout checks and overlap with the model screen

Run singleton_layouts.rb with eager triples. Keep every direct call
occurrence, including repeated names with different layouts. Of 62
hypotheses, 56 slots already had a visible model candidate in 248.
27 of those pass every screened layout, 26 have an unavailable body
and three unsupported syntax or binding. Of six additional slots,
three pass and three have unknown bodies. A passing layout does not
prove the parameter type, and an unsupported layout is not necessarily
invalid Ruby. Defer the three new matches.

### 292. Hidden vertices before input projection

Run projection_bridges.rb. Inspect the graph before InputCut inlining,
with receiver-to-result edges marked and excluded from transfers.
Its four hidden vertex counts are 6, 20, 18 and 12 outside retained
target and external keys. None of the 1760 isolated slots touches a
hidden vertex by a value transfer in either direction. This rules out
recovering these connections merely by retaining those vertices. It
does not address information lost earlier during source extraction.

### 293. Singleton slots sharing expression occurrences

Run singleton_overlap.rb. Of 1760 isolated slots, 109 belong to a
cross-kind expression group in AssignmentOverlap. Prioritizing known
peers, zero share a leaf with a derived target, two with paid slots,
86 with another isolated slot (44 results, 42 fields), and 21 only
with other unresolved targets. Mere syntactic overlap may involve
reassignment or alternate exits. It supplies no type by itself.

### 294. Shared check on a final assignment

Run shared_store.rb. Of the 44 isolated result slots paired by
occurrence, three lack a plain final assignment and 12 have competing
lexical stores. 29 pairs pass this syntactic screen, allowing at most
29 fewer checks on 58 slots. A check would need to validate the RHS
once before storage and return it unchanged. The screen supplies no
candidate type and does not exclude outside writes, pre-initialization
reads or nonlocal exits. Defer the sub-40 saving.

### 295. Consumer screens on isolated call results

Run singleton_consumers.rb with eager triples. Intersect recorded
ordinary-class support for subsequent selectors from request roots
and direct lexical receiver uses. Among 820 slots, 682 have no
screened use (577 results, 70 fields, 35 arguments). Four have no
indexed match, 12 have one, nine have two to five, 113 have more.
Even the one-to-five screen is below 40. Conditional uses can demand
different classes on separate paths. Neither a finite receiver set
nor a free review follows from the snapshot.

### 296. Same-name contexts for 577 result slots

Run singleton_contexts.rb. In indexed definitions 226 lack a same-name
send. Of 351 with mentions, 181 have at least one lexical destination
match. Across all mentions 34 only occur as nonfinal statements,
48 only in statement-tail position, 85 only in argument or association
nodes, 24 stores, 32 predicates, 20 receiver-like call parents, 17
other and 91 mixed. Of the 85, 64 have a direct candidate. Statement
tails need not escape. A name can refer to another owner, and a
discarded occurrence does not establish a void contract.

### 297. Bind consumed results to application formals

Run consumer_bindings.rb. Of the 85 argument/association-only
targets, 21 lack a direct inner call, three have no qualifying
outer send, 24 have unresolved outer receivers, 32 lack a unique
indexed outer body and five combine both limitations. Zero bind
to an application formal. Distinguish direct keyword values from
nested hashes and explicit return argument lists. For 61 targets
there is at least one outer call to investigate outside the index.

### 298. Consumer layouts in pinned gems

Run consumer_gems.rb with eager triples. For 61 targets, require the
recorded first entry for lexical destinations. For unknown receivers
try any same-name recorded gem body as an optimistic screen. Require
a pinned body and an actual-to-formal match. 42 have no match, six
only lexical matches, nine only name matches, one both, and three
name matches with other unmatched occurrences. Even the 19 with
any match fall below 40. Binding alone supplies no parameter type.
Retire consumer tracking after three unchanged rounds.

### 299. Schema and attribute hints across isolated slots

Run schema_hints.rb. Index explicit t.column_type calls in db/schema.rb
and literal attribute name/type pairs in the application Ruby input.
No implicit IDs or type conversions inferred. Among 1760 slots, 144
match only the slot name, 12 only all terminal selectors and seven
both. 149 have a single type spelling, 14 have two and 1597 no match.
Six matches involve attribute declarations. A column and a parameter
of the same name need not belong to the same model or share a type.

### 300. Owner checks for name-matched schema hints

Run schema_owners.rb with eager triples. Among 151 slot-name hits,
79 lexical owners are not recorded models. For the other 72, first
instance lookup finds no entry for 28, another method for eight and
a GeneratedAttributeMethods owner for 36, all parameters. This does
not establish which table or actual argument is used. For example a
string can be passed to a setter before an integer cast. Defer at 36.

Rounds 291-300 left the score at 1296. Retaining hidden vertices
did not reconnect any singleton. Shared stores save at most 29
checks, consumer layouts reach 19 and schema names leave 36 after
owner filtering. Move from names to explicit conversions in the
expression itself. Keep guards outside the score.

### 301. Explicit result conversion syntax at the fixed selection

Run conversion_exits.rb. Inspect unique unresolved unpaid return
definitions with explicit exits and terminal expressions. Five have
only partial coverage by conversion names, one has complex syntax,
two include container conversions and zero have only plain scalar
conversions. Granting all eight rows adds two downstream. Names alone
do not establish Ruby dispatch. Defer this screen below 40.

### 302. Boolean check hypotheses across result exits

Run boolean_exits.rb. Among unresolved unpaid result rows with a
comparison or predicate exit, separate 19 other unknown alternatives,
seven nil alternatives, three safe sends and one match-index call.
158 remain syntactic guard candidates, 142 with single-exit syntax,
43 already present in the original guard table. Even granting all
158 rows reaches zero further targets. Predicate names and comparisons
do not imply boolean results. For example a predicate may return a
record. No guards installed and no dispatch or result credit.

### 303. Boolean hypotheses inside the guard table

Run boolean_table.rb. Add bool only for screened single-exit results
with leaks and no incompatible initial value, then repeat pruning.
Logical guards 408 to 523, open inputs 525 to 678, supported slots
448 to 565, outside both paid and derived 281 to 398. All 117 new
outside slots are conditional. Two outside the candidate list still
have their own guards, one also has an unpaid review. Guard support
does not establish structural propagation or eliminate any review.
No executable changes. Even a method ending in ? may return a record.

### 304. Counterexample screen for new boolean support

Run boolean_risks.rb with eager triples. Two of 117 new supported
slots are indirect. Among the 115 direct slots, 39 have a same-name
implementation with compatible call layout and a syntactic nil exit,
62 have unresolved body results and 14 lack any matched body. Scan
application and pinned gem definitions using recorded source positions.
The screen does not prove that any particular implementation runs or
that a syntactic exit is reachable. No guard is certified safe.

### 305. Evidence audit of the current structural score

Run score_provenance.rb with current audit projects. Traverse every
dependency until a paid token or literal, without carrying a receiver
type across a result transformation. Every scored row has a recorded
premise. The decision-free 343 have 300 single literal tags, 20
boolean pairs, 21 nullable pairs and two other pairs. Among 953
followers, 538 depend on external decisions alone, 281 slot decisions
alone, seven both and 127 require reviews (122 include free_result).
All four categories retain structural premises. Availability under
a review is not a concrete result signature. The score and decision
prices are unchanged. No unconditional claim follows.

### 306. Premises on decision-free rows

Run base_premises.rb. Union assumptions transitively per target.
All 343 list lexical self, 238 body identity, 68 field identity,
initialization and store coverage, 56 dispatch, 56 result coverage
and 42 caller coverage (overlaps). 128 results list only body identity
and lexical self. An independent syntax walk reproduces all 128 sets
of normal literal exits without needing the identity of self for
the value. It does not prove that this body is selected. Other rows
are 108 results, 40 parameters and 67 fields. Keep the conditional
score unchanged.

### 307. Snapshot agreement for literal bodies

Run base_lookup.rb with eager triples. For all 128 literal results the
owner lookup matches the indexed definition and source slice. Inspect
both instance chains of named classes and singleton chains of named
classes and modules, including extensions. 112 have matching first
entries throughout those chains, four have a different first entry
somewhere and 12 have no recorded receiver chain in this screen.
An override need not change the result type. Anonymous receivers,
dynamic definitions and unobserved loads remain unknown. No waiver.

### 308. Lexical read order for base fields

Run base_fields.rb. The 68 targets comprise 67 fields and one
dependent result. 15 fields have a top-level assignment in the
indexed initializer, nine with a read lacking an earlier direct
store in its own method. Of the remaining 52, 41 lack indexed
explicit reads, five have only reads after a direct same-method
store, six have potentially earlier reads. The dependent result
also falls in this last group. None of these seven includes nil
in its current candidate tags. Order is lexical, not reachability.
A constructor may return early, and templates or generated readers
may access a field absent from this scan.

### 309. Reader candidates outside Ruby bodies

Run base_readers.rb with the four root/project/probe-directory triples.
Of the 41 fields without an explicit owner read or initializer store,
34 have a same-name read in at least one ERB template in that app.
33 of those have no matching method in the recorded lookup chain and
one has a method without a matching literal reader declaration at its
source line. The remaining seven have neither signal. Tag extraction
is heuristic and 16 joined fragments failed parsing. Name overlap does
not establish a render path or initialization order. No credit.

### 310. Withhold one premise at fixed payment

Run premise_loss.rb with four root/project pairs. Force each group of
rows requiring a tag to stop, then close from the same paid keys. Losses
overlap. Columns are lost base, total lost, excluding action returns,
and currently untyped lost. Baseline 343 / 1296 / 1024 / 262.

| withheld | base | all | filtered | untyped |
|---|---:|---:|---:|---:|
| lexical_self |343|1289|1017|260|
| dispatch |56|877|657|181|
| body_identity |238|877|605|107|
| constant_identity |11|597|379|89|
| external_coverage |0|550|334|60|
| after_initialization |68|265|263|90|
| same tag restricted to zero-payment closure |68|69|68|15|
| all_calls |42|260|260|107|

Retrospective 301–310. Neither boolean hypotheses nor name overlap
justified extra credit. The base-only initialization cut misses 196
losses including 75 currently untyped. Next isolate the non-base
initialization obligations and their first reads. These are dependencies
of conditional proofs, not observed errors or possible score gains.

### 311. Initialization outside the base cut

Run paid_fields.rb with the four root/project pairs. Follow required
inputs up to paid boundaries, retaining a paid field when the consuming
edge itself requires initialization. Group each affected target once
in priority order (all / excluding actions / currently untyped).

* Possible early explicit read without direct initializer store 90/89/20.
* Uncertain order without direct initializer store 2/2/1.
* Possible early method-local read with direct initializer store 25/25/17.
* No field endpoint on tagged edges 3/3/1.
* At least one explicit read after a direct statement store 27/27/9.
* No explicit owner read found 49/49/27.

Total 196/195/75. These are target counts. A prior callback could
initialize a field before entry and a constructor could return before
its store. The scan establishes neither reachability nor a nil value.
No score change.

### 312. Paid external roots

Run external_roots.rb with four root/project/probe-directory triples.
At fixed payment 498/51/1 affected targets require one/two/three external
contracts. The 146 paid contracts split into 113 gem, 19 application,
5 other and 9 unknown by test lookup at the recorded owner. Group gem
entries by owner, method, versioned path suffix and line. 18 pairs
recur across applications, saving at most 18 decisions by this criterion.
No sharing credited. Identical implementations can return the supplied
argument or invoke different overrides.

| external inputs required | all | excluding actions | untyped |
|---|---:|---:|---:|
| only repeated gem entries |346|154|15|
| other gem-only sets |146|130|24|
| application only |29|24|7|
| other only |5|5|1|
| mixed |5|3|2|
| unknown only |19|18|11|

These are proof dependencies, not independent value origins.

### 313. Unpaid external contract ceiling

Run unpaid_bodies.rb with four root/project/probe-directory/mounted-gems
tuples. Replay fixed payment and grant contracts in each group together.
Of 221 unpaid external contracts, 77 match an explicit Ruby definition
at owner/name/line. Granting all 77 adds at most 33 (excluding actions
33, currently untyped 11). Separately, call tails 29 add 15, complex
37 add 13, reads 4 add 2, literal-shaped 1 adds 1 and explicit return
6 add 1. The 144 unresolved add 13 alone. All 221 together add 50/50/15
including four requiring both groups. No credit. This ceiling concerns
these matched definitions at fixed payment only. Defer the 33.

### 314. Do external and review gaps describe the same call?

Run joint_roots.rb with four root/project pairs. Traverse unpaid inputs
until the fixed paid closure. Of 296 targets needing both, 149 need one
contract and one review. For 291/280/87 (all/excluding actions/untyped)
no review message matches any missing contract name or corresponding
memo source. Two have partial overlap and three only matching memo
reviews. Even crediting every overlap gives five candidates under the
recorded names. Aliases and delegation could relate distinct calls.
No name match proves identity. Defer direct merging.

### 315. Missing contracts upstream of review paths

Run upstream_contracts.rb with four root/project pairs. Stop upstream
traversal at the paid closure. Of the 296 joint gaps, 162/155/40 have
all outstanding reviews at step zero with a missing external contract
as the receiver root. Five more (5/5/3) need indirect dependencies.
119/115/42 involve later steps, 5/5/3 have partial links and 5/5/4
have none recorded. Indirect links include proof requirements and
cannot establish value transfer. The five biggest direct groups by
root message name cover 29, 21, 8, 6 and 5 targets. Investigate common
implementation shapes across names. No credit.

### 316. Source shapes for direct receiver contracts

Run receiver_bodies.rb with the same four tuples as unpaid_bodies.rb.
85 distinct app-local contract keys feed 162 targets. Of these targets
29/29/0 have a memoized constant constructor tail, 24/23/15 another
memoized tail, 5/5/4 a call and 7/7/0 another explicit body. Nine lack
a chain or local path. The remaining 88 involve at least one unmatched
definition in a readable parsed file. At its recorded line 67 have
other calls (one mixed with an explicit body), 15 no call, 4 attribute
macros and 2 dynamic definition calls. A call at that line is a clue,
not proof of code generation. Even a constructor tail may reuse a
previously assigned value or invoke an overridden new. No credit.

### 317. Generated source lines and longer paths

Run receiver_macros.rb with the same tuples as receiver_bodies.rb.
The 67 direct targets with other calls split into attribute generation
25, association generation 7, proc 17, delegate 12 and class/module
attributes 6 (one mixed). Including 119 longer paths, even counting
mixed cases, these families touch 28, 11, 25, 27 and 6 respectively.
Defer each. A source line alone cannot verify generated semantics.
Across both groups 69 targets (68 excluding action returns, 28 untyped)
have only non-constructor memoization shapes at recorded roots, with
three additional mixed cases. Investigate the RHS and all other stores.

### 318. Memoized receiver RHS and competing stores

Run memo_receivers.rb with the same tuples as receiver_bodies.rb.
Among 69 targets, 56/55/20 use a begin expression ending in
Parameters.new with a second same-file write. The fixed Rails setter
wraps Hash values but preserves others. For example, assigning a string
makes the next getter reuse a truthy string. Constructor identity alone
cannot settle this receiver. The remainder have one same-file syntactic
store each (parenthesized 6, parse 4, view_context 1, other begin 2).
This scan counts matching field names across a file, not all runtime
writers. No credit. Next check which downstream messages could resolve
even under an optimistic exact Parameters receiver.

### 319. Exact Parameters counterfactual

Run params_steps.rb with the same tuples as memo_receivers.rb. Assuming
an exact Parameters receiver, every first message has an indexed
same-name definition. Only 21/20/12 targets have all outstanding steps
at depth one. Maximum outstanding path lengths 2, 3 and 4 account for
28, 6 and 1 more. The longer paths start with require (28), [] (6)
or expect (1). Rails require can return false for a present false
parameter, so preserving the receiver class across that call is unsafe.
No argument, result, receiver or dispatch waiver. Defer the 21.

### 320. Receiver guards at reviewed path entries

Run receiver_checks.rb with the same tuples as receiver_bodies.rb.
Count one hypothetical B guard per app, owner slot and request index,
deduplicating repeated steps and downstream targets. This is a logical
placement policy, not a minimum across possible source rewrites.

| candidate | targets / excluding actions / untyped | guards | reviews still due | beyond first |
|---|---|---:|---:|---:|
| memoized constructor spelling |29/29/0|43|43|0|
| Parameters candidate |56/55/20|58|102|44|

Retrospective 311–320. Score unchanged. A nominal guard permits subclass
and singleton overrides. It also cannot certify the next result. No
guards installed, no waivers. Stop pursuing receiver-only guards here.
Next measure guardable return boundaries across the same joint gaps,
requiring independent evidence for a proposed result type.

### 321. Guarding results in the joint gap

Run joint_checks.rb with four root/project pairs. Intersect the original
GuardTable fixed point with the 296 review-plus-contract targets after
payment. 232/223/79 lack a forward literal anchor. Each of the other
64 candidate checks supports just its own target within this cohort.
37/35/4 have only nil (55 open inputs), leaving 27/27/9 with a non-nil
alternative (35 inputs). An alternative exit is not evidence that all
other inputs satisfy its type. No checks installed and no credit.
Defer the 27. Investigate missing anchors separately.

### 322. Syntax limits for unanchored results

Run joint_messages.rb with the four pairs. Classify terminal messages
of receiver requests attached to each unanchored target. Of 232, ordinary
names cover 171/162/52, lookup 12/12/9, operators 28/28/4, predicates
9/9/7, conversions 2/2/1, mixed 1/1/0 and indirect 9/9/6. Zero writer
names even among mixed rows. Ordinary source extraction already excludes
attribute writes from receiver requests. Neither == nor ! guarantees a
boolean under Ruby overrides. The largest single name touches 28.
No syntax credit. Next inspect implementation coverage across names.

### 323. Same-name source positions across the eager index

Run joint_definitions.rb with four root/project/probe-directory triples.
For each ordinary terminal name include every own and instance entry
in the same application, with no receiver or arity filter. Prioritize
absent 3/3/1, opaque or mismatched 91/87/33, multiple indexed positions
30/26/6, then one position per name 47/46/12. The latter spans at most
20 app/name pairs. Multiple owners can share a line. Missing dynamic
dispatch and external inputs remain unknown. No waiver.

### 324. Body tails behind single indexed positions

Run joint_tails.rb with four root/project/probe-directory/gems tuples.
Of 47, another call ends 35/34/8, other syntax 8/8/3, literal-shaped
1/1/0 and no unique matching def 3/3/1. Explicit return is screened
before inspecting tails. Even the literal candidate lacks a dispatch
proof. Defer this route. Next quantify why the 91 opaque positions
were excluded before checking any more bodies.

### 325. Why same-name lookup remains opaque

Run joint_opaque.rb with the eager triples. Every one of the 91/87/33
targets has at least one indexed app or gem position per requested
name. Competing entries lack locations for 83, carry other external
paths for 79, internal paths for 25 and original-name mismatches for
33. Hidden inherited entries affect 10 (overlapping). Only five have external paths alone. Reading more
files cannot discharge the 83 missing locations. Keep all unknowns.

### 326. Argument filtering ceiling with the current definition table

Run argument_ceiling.rb with eager triples. Even if every source-backed
competitor could be rejected by argument shape, zero-location entries
lack signatures in this table. For each target take the maximum count
of such owner-side entries across its requested names. At least two
remain for 69/66/24, one for 14/13/4, zero for 8/8/5. Hidden markers
do not count. Therefore at most 22 targets could reach at most one
entry per name and at most eight could retain a unique source-backed
candidate by this filter alone. This counts owner entries, not distinct
native implementations. No credit. Defer argument-only filtering.

### 327. Multiple messages on a local value

Run prior_reads.rb with four root/project pairs. Over 898 gated targets,
prioritize a terminal local receiver with different messages and either
no syntactic local store or a single top-level assignment before all
those calls (54/52/32). Exclude scope/reflection risks (20), other
stores (10). Remaining targets have one local message (62), field (50),
send receiver (660), other (33), or memo-only (9). Repeated sends do
not imply identical values. Only 7/7/1 of the 54 have a different
non-safe-navigation ordinary send as a separate earlier top-level
statement. This is syntactic ordering, not a dominance or successful
dispatch proof. Branches, reflective writes and method_missing remain
possible. Defer the seven. No credit.

### 328. Repeated receiver expressions versus repeated projections

Run send_identity.rb with four root/project pairs. Of 660 gated targets
whose terminal receiver is a send, priority counts are writer 0, safe
4, block 14, remaining tap 0, new 1, implicit 236, constant 80, other
325. No writer-based RHS transfer. By Prism object identity, 665
receiver expressions feed one target, 38 feed two and two feed three.
The 40 shared expressions touch 75/58/13 distinct targets, each with
one consuming call node and one message. These are projections of the
same syntax, not independent observations. Repeated evaluation remains
possible. No change to review charging or score.

### 329. Shared terminal checks across all gated targets

Run shared_checks.rb with four pairs. Of 898/866/370, shared terminal
call nodes touch 89/68/20 targets. The 48 nodes give 50 excess target
incidences over one per node. No node has two distinct GuardTable
guard targets with identical surviving type sets. Thus zero candidate
checks can be merged by this criterion, even before proving that a
single check covers all incoming alternatives. Memo-only targets
remain in the denominator. No change to review counts.

### 330. Retrospective on evidence after removing review costs

Run residual_evidence.rb with four pairs. Freeze all 393 decisions
including 183 paid targets. Do not reallocate reviews or count paid
targets as derived. Cross the remaining 2455 with the original
GuardTable evidence before and after pruning.

| incremental stage | empty | pruned | nil only | non-nil candidate |
|---|---:|---:|---:|---:|
| grant all outstanding reviews |107|1|4|8|
| also grant all external contracts |270|1|46|29|
| still blocked |1769|23|112|83|
| missing |2|0|0|0|

321–330: no score gain. Review-only relaxation gives 1416, both
give 1762. Neither is a credited type result. Of 1989 still outside
the closure, 1771/1685/739 have no forward anchor even before pruning.
At this fixed payment, at least 1561 of those 1771 must be reached
even granting every other unpaid target (3751 eligible, 210 spare).
This lower bound does not apply to changed payments. Shift from
same-name dispatch to missing value evidence in this cohort.

### 331. Open value inputs after both optimistic grants

Run residual_origins.rb with four pairs. Follow only GuardTable value
links and count each projected open edge once per target, even through
diamonds. Do not follow receiver-to-result edges. Of 1771, 1479 have
one open edge and 292 have several. Among single-edge targets, 1358
edges occur once, 59 twice and one three times. Edges are obligations,
not necessarily distinct runtime origins. Leading homogeneous groups
(all/excluding actions/untyped) are no visible call 252/252/97,
complex call 247/203/79, parameter shape 228/228/119 and receiver
163/160/72. Mixed reasons affect 181/172/105. No credit.

### 332. Potential incoming sends from indexed gem source

Run gem_incoming.rb with four root/project/probe-directory/gems tuples.
Scan the 13953 distinct per-app gem Ruby paths in the eager definition
indexes (2698/2759/4811/3685, zero failed parses or inaccessible paths
in this subset). For 235 parameter roots affecting 252 targets, require
a candidate for each root. No matching spelling for at least one root
172/172/55, spelling only 34/34/15, explicit actuals under Binding.match
28/28/17, literal-shaped actuals 18/18/10. Include new for initialize.
The 46 with actuals are optimistic leads within this binding model.
Receiver identity, generated calls and complete coverage remain open.
No evidence from runtime values and no credit.

### 333. Owner clues for shape-compatible gem calls

Run gem_owner.rb with the same tuples as gem_incoming.rb. Among 46,
zero have a matching spelled class receiver or direct constructor
receiver for every root. Prioritizing implicit or explicit self in a
file containing a method on the target owner's recorded lookup chain
gives 15/15/12, other self 23/23/12, unresolved receivers 7/7/3 and
other constant forms 1/1/0. A shared file can define unrelated modules.
This is a spelling screen, not exclusion of dynamic calls. No credit.
Defer the 15 and examine the 247 complex calls.

### 334. Block exit evidence among complex calls

Run residual_blocks.rb with four pairs. Map each residual input to
its original AST by edge identity. Homogeneous groups: block call tail
138/95/38, non-inline block 41/40/10, other body 28/28/13, safe
navigation 22/22/10, literal shape 6/6/2, control transfers 4/4/2,
container 3/3/1, local 3/3/1. Mixed 2/2/2. Literal block values alone
do not settle a call result (each may return its receiver even when
the block returns an integer). Defer the six. No credit.

### 335. Yield syntax behind call-ended blocks

Run block_forwarding.rb with the four root/project/probe-directory/gems
tuples. Across 138 targets, one has a same-name candidate ending in
yield without explicit returns, but also competing entries. Zero have
only direct candidates. Another 97/55/25 have a same-name body with
yield in a statements body for every required call. Other bodies
34/33/12, missing body for at least one call 6/6/1. These are lexical
screens, including nested syntax. Neither arity nor dispatch is proved.
No credit. Next distinguish yield in result position from discarded
values in the 97.

### 336. Yield result positions

Run yield_positions.rb with the same tuples. Of the 97 non-direct
candidates, 23/22/6 have a syntactic result route via conditional,
assignment, explicit return or related exit syntax. Nine more (9/9/0)
require a wrapping call to return its block value. The other 65/24/19
remain unresolved, including potential local aliases and discarded
results. This screen can include nested returns and alternative exits.
It does not establish all-path forwarding. Including the prior direct
candidate gives 33 under these patterns. Defer. No credit.

### 337. Formal groups in the empty-evidence cohort

Run residual_formals.rb with four pairs. Among 228 targets, Ruby
packaging concerns 16 positional rest, 12 keyword rest and 5 blocks.
These do not establish element types, value types or block signatures.
Defer 33. Required 121, literal default 39, nil default 25, other
default 10. A default says nothing about explicit inputs. Excluding
packaging, 58 methods have one affected formal. Another 47 methods
group 123 affected formals (123 excluding actions, 66 untyped):
27 pairs, 15 triples, three groups of four and two of six. A common
caller may expose several values. Charges unchanged.

### 338. Whole-call argument binding

Run formal_tuples.rb with four pairs. For 47 methods require an
ordinary Binding.match over all positional and keyword parameters.
Include constant new calls with matching final class spelling for
initialize. Among indexed app Ruby calls, 16 methods have all shapes
matching (39/39/26 formals), two partial (10/10/8), eight rejected
(18/18/14) and 21 absent (56/56/18). Across matches eight formals
have only literal-shaped actuals or defaults. Unmatched sends,
receiver identity and invocation coverage remain unresolved. The
56 absent split into 33 other instance, 10 initializer, 5 perform
and 8 singleton formals. No credit.

### 339. Indirect tuple candidates

Run indirect_tuples.rb with four pairs. Add statically parsed ERB
calls and constant perform_now/perform_later sends for the absent 56.
Compatible same-name ERB calls affect 21/21/6, potential job transfers
2/2/0, incompatible shapes 8/8/1, no match 25/25/11. No templates
rendered. The heuristic skips parse failures, does not identify view
contexts and does not validate job serialization. Defer 23. No credit.

### 340. Retrospective on multiple missing inputs

Run residual_joins.rb with four pairs. Of 292 targets with multiple
open inputs, all open edges belong to one graph row for 217/209/106
(88 same reason, 129 mixed). Multiple rows account for 75/70/45
(23 same reason, 52 mixed). No exact set of reasons exceeds 20.
331–340 found no score gain from caller spelling, block exit shapes or
grouped argument syntax. Shift to the common output of the 217
single-row joins. A B check would require a checkable type hypothesis
and coverage of every exit. A single row need not mean one executable
program point. Neither conditions nor placement are assumed.

### 341. Placement candidates for single-row joins

Run join_sites.rb with the four pairs. The 217 targets map to 212
distinct rows. 93 method tails without screened bypasses touch
96/89/52 targets. Alternatives are 52 argument entries, 41 field
rows affecting 42 targets, 16 non-statement bodies affecting 17,
eight early-control and two exception cases. At the 96 tail targets
the existing syntactic tests give 26 boolean hints, no literal
or scalar conversion hits and 70 without these signals. A predicate
can return a truthy non-boolean. Placement does not certify the type
or dispatch. No B checks installed. Defer the 26.

### 342. Entry checks and argument evidence at joins

Run join_entries.rb with four pairs. Of 52 argument targets, 51 have
statement bodies and one a begin body. No explicit same-name local
access was found in parameter syntax. Five declare defaults. Across
shape-compatible same-name calls and declared defaults, 44 have a
mapped call value, 38 have only opaque expressions, eight no value,
five partial literal evidence and one uniform literal set. Three of
the six with literal evidence have only nil as a literal. Matching
names do not prove dispatch or caller coverage. No checks or credit.

### 343. Physical stores behind single field rows

Run join_stores.rb with four pairs. The 41 field rows behind 42
targets have 117 syntactic instance writes or targets in indexed
owner methods. Six single writes touch 7/7/4 targets, multiple simple
writes 26/26/9 and compound or target forms 9/9/5. No plain RHS
matches the literal-tree screen. Dynamic writes remain unknown.
A single graph row does not imply a common store. No credit.

### 344. Local reads across conditional assignments

Run reaching_locals.rb with four pairs. Trace projected local edges
by AST identity. Union if/unless and short-circuit arms, preserve
the incoming value on an omitted arm and replace it on direct writes.
Opaque writes retain unknown. Among 98 targets, 7/7/1 have single
reaching writes per read and 7/7/6 have multiple reaching alternatives.
No separate unset group after excluding unknown (26/26/18) and scope
risks (58/58/17). This syntactic screen retains infeasible arms and
does not certify assignment or execution order. No credit.

### 345. Local-specific scope screen

Run local_scopes.rb with four pairs. Ignore blocks and lambdas only
for the syntax screen if they neither contain the selected read nor
reference the same local or named parameter. Retain reflective
uncertainty. Scope risks now 49/49/11, other unknown 30/30/22,
incoming parameters 3/3/0, single writes 9/9/3 and joins 7/7/6.
Of 16 with expression sources, 12 have only calls and four other
forms. None has complete literal-tree evidence. No credit.

### 346. Local scope risk breakdown

Run local_blocks.rb with the same pairs. Among 49, prioritize a
same-name positive-depth write (1), a read inside a block or lambda
with a matching parameter subtree name (45/45/11), a block-local
write (2) and other (1). Nested parameters may shadow each other.
No binding identity is inferred. Stop local assignment screening after
three unchanged rounds. Check actual yield sources for the 45 next.

### 347. Producer syntax of block-local reads

Run local_yields.rb with four pairs. Require an innermost explicit
block, depth-zero read, named required parameter and no same-name
write in the block. Among 45 targets, 42 have one matching name,
receiver syntax and argument index combination for the named reads.
Two have other parameter forms and one has mixed combinations.
The largest groups by message are each (18), tap (11) and map (5).
The position alone cannot establish yielded values, destructuring
or receiver identity. No credit. Defer individual messages.

### 348. Container origins without other open input kinds

Run residual_containers.rb with four pairs. The 52 targets have
only hash (30) or only array (22) open edges. Recursing through keys
and values in priority order gives calls 22/22/5, other unknown
expressions 8/8/0, empty containers 20/20/4, literal-shaped leaves
only 2/2/0. The outer construction does not establish element types
after mutation or prove every alternative of the destination. Defer
the two. No credit.

### 349. Residual expression syntax

Run residual_expressions.rb with four pairs. Of 72 targets, case
accounts for 17, self 11, super including forwarding 10, constants
10, implicit it 8, conditional writes 5, parentheses 4, multiple
assignment 2, rescue modifier 2, numbered match reference 1 and mixed
2. Expanding case with implicit nil and rescue alternatives leaves
3/3/0 with literal-shaped evidence on every open expression. This
does not check the other graph obligations. Defer three. No credit.

### 350. Retrospective on necessary boundary coverage

Run residual_boundaries.rb with four pairs. Group the 1771 targets
by their existing open value inputs. Entry includes missing calls,
parameter and argument shape and unknown actuals. Send includes
receiver, external call or constructor, complex call and free result.
Local includes local binding, expression, container, memoization,
complex store and control flow. Everything else remains other.

| family | only | touched | excluding actions | untyped | necessary targets |
|---|---:|---:|---:|---:|---:|
| send |711|816|745|330|606|
| entry |562|575|575|255|365|
| local |350|419|409|193|209|
| other |30|85|71|32|0|

Counts overlap. At unchanged payment only 210 unpaid targets can
remain open. Ten targets touch both send and entry, so at least 1171
of their union of 1381 must be addressed. Even granting every other
unpaid target gives 2370. These bounds concern target cohorts, not
necessary rules or proof paths. Alternate proofs could bypass inputs.

341–350: no gain. Local syntax alone cannot cover the gap. Shift to
the 816 send targets collectively. Measure whether existing app and
gem definitions can supply common output evidence across call sites
without treating receiver availability as a result type.

### 351. Shared indexed positions across residual sends

Run residual_sends.rb with four root/project/probe-directory triples.
Map stopped sends by edge identity, projected receiver results by a
unique request with the same root in that row. Prioritize unmapped
14/13/9, absent names 9/9/6, opaque entries 514/493/233, multiple
positions 143/135/48 and a single indexed position per required name
136/95/34. Twenty app-local single positions occur for more than one
target and touch 89/49/16, including targets with other unresolved
inputs. This is name coverage, not proof of dispatch. No credit.

### 352. Recursive same-name tail screen

Run residual_tails.rb with four root/project/probe-directory/gems
tuples. Of 136, 78 stop at the initial method name, 51 at depth two,
six at three and one at four, counting unresolved lookups. Terminal
forms are if 60/20/6, no longer a single position 47/46/18, unmatched
def 16/16/7, reads 5, begin 4, explicit control 2, memoization 1 and
self 1. No direct literal or constant-constructor endpoint. This
screen follows names without validating receivers, block behavior,
arity or dispatch. No credit. Examine the 60 conditional tails.

### 353. Conditional exits behind indexed names

Run residual_branches.rb with the same tuples. Of 60 conditional
targets, 43/3/4 reach a negotiate_format assignment with a call and
implicit nil among the syntactic alternatives. Rails respond_to
can raise on negotiation failure and conditionally invoke a response
on success. Ten have block_given? predicates: four indirect, five
block arguments and one direct inline block. Seven other conditions.
No target has literal evidence for all leaves. The name-based trail
does not establish dispatch or execution. No credit.

### 354. Registration bodies at negotiation candidates

Run format_callbacks.rb with the same tuples. The 43 candidates are
direct respond_to calls. Registration syntax shows only call-ended
callbacks 31/3/3, both bare and call-ended 4/0/1, only bare 4/0/0
and call-ended plus other exits 4/0/0. No literal callback exit
matched. Collector.response can select a variant or a fallback and
a bare registration is not a proof of a nil result. The remaining
39 with nested sends are below threshold. No credit.

### 355. Agreement across multiple indexed definitions

Run multiple_results.rb with four root/project/probe-directory/gems
tuples. Of 143, at least one required definition lacks a unique
matching def for 94/91/30. Of 49 fully matched, 42/38/14 have differing
tail categories or messages, five have a common coarse form and two
have a common send name. No target has matching literal sets for every
required name. Of 372 distinct indexed positions, 80 unmatched and
seven literal-shaped. Coarse syntax agreement does not imply type
agreement. No credit.

### 356. Source lines for unmatched indexed methods

Run multiple_macros.rb with the same tuples. The 80 unmatched
app/position/name entries occupy 57 app/file/line combinations:
18 delegate, 18 reader-like, 4 batch, 3 dynamic, 3 without calls
and 11 other. A delegate line occurs for 61/59/21 targets, including
36 for which all unmatched entries are on delegate lines. This does
not establish that the declaration generates the requested method.
No credit.

### 357. Literal delegate targets at competing positions

Run multiple_delegates.rb with the same tuples. Of 28 app/position/name
entries on delegate lines, 14 list the requested spelling and use a
literal method-like target with no enabled allow_nil or prefix. These
touch 43/42/15 targets. The other 14 lack a matching literal method
argument and touch 18/17/6. A dynamic list can still include the name.
No field or constant receiver was established. The 43 still need the
reader result, delegated dispatch and competing alternatives. No credit.

### 358. Receiver syntax under opaque competition

Run opaque_receivers.rb with four eager triples. Of 514, maximum
same-name zero-location count is zero for 50, one for 56 and at
least two for 408. Prioritize call receivers 248/242/136, locals
77/76/49, fields 16/16/10 and other expressions 31/31/13. For the
remaining 142, lookup using the lexical owner for self, constant
spelling or scalar syntax gives same-name app/gem locations for all
sends in 22/17/1. Other 120/111/24 unresolved. Lexical self can be
overridden and unqualified constants shadowed. No credit.

### 359. Immediate producers behind opaque send receivers

Run opaque_producers.rb with four root/project/probe-directory/gems
tuples. Among 248, another nested call intervenes for 72/70/51,
the immediate producer has dynamic receiver syntax for 40/38/21,
lookup is opaque for 47/47/13 and explicit def matching fails for
27/27/14. Of 62 remaining, 19 end in memoization, 13 forward calls,
eight conditionals and four constructor shapes. No literal endpoints.
Counterfactual lexical lookup does not resolve inherited overrides,
constant identity or unknown inputs. No credit.

### 360. Retrospective on nested opaque sends

Run opaque_chains.rb with four eager triples. Of 72/70/51 targets,
maximum receiver-chain lengths 3/4/5/6/7 account for 37/19/12/2/2.
Origins by first receiver syntax: self 33, constant 11, local 18,
field 6, mixed 2 and other 2. Even across apps the largest combination
of first receiver form and first message touches six. No credit.

351–360: heading from terminal message names toward implementations
has not changed the score. Of 816 targets at least 606 are necessary
at fixed payment. Even resolving all 302 outside opaque competition
leaves at least 304 needed inside it. Shift to the caller side: test
how many of the 514 depend on parameters or fields with statically
traceable assignments, including inputs outside the immediate send.
Keep dynamic alternatives and do not count identity by spelling.

### 361 — Caller-side roots of opaque sends

Follow the receiver spine only, leaving argument calls separate. Across 514
targets, homogeneous self roots cover 174/169/68 and constants 128/116/36.
Unmodified required positional parameters cover 19 (17 open, two paid),
instance fields 26 (21 open, four paid, one structural base). The seven
structurally available roots cover 7/7/6. This neither identifies runtime
classes nor proves intermediate calls. Written locals 37, possible shadowing
29, other locals 18, literals five, other expressions 40 and mixed states
38 stay separate. Even including mixed states, parameter and field incidence
is only 33 and 35 respectively. Defer each. Next examine self roots across
possible concrete descendants, including inherited implementations. No credit.

### 362 — First dispatch across recorded self hosts

Invert the test definition table's object ancestry for classes and singleton
ancestry for classes and modules. Include overriding descendants even if the
lexical caller might be shadowed. Require the same owner, original name and
app/gem source per first call on all recorded hosts. Of 174 self-root targets,
72 had only single-host lookups and 11 had agreement including multiple hosts.
Four of these 83 are direct (4/4/1), leaving 79/77/45 with further calls.
Two targets exposed different implementations, 17 lacked hosts and 72 had
unresolved lookups. Unknown takes priority over disagreement. Recorded hosts
do not exhaust possible receivers (including rebound self and late extensions).
No confirmations waived. Next trace first-method return evidence for the 79.

### 363 — First return evidence on 79 continued self chains

Join the first recorded implementation on each continued path to the
projected graph by owner, side and method name. No product types enter this
join. Of 79 targets, 38/36/23 have open application returns without literal
anchors, 4/4/2 have open returns with one propagated literal candidate and
34 have no corresponding row (22/22/14 gem, 12/12/5 application). Three
targets have mixed states. None of the homogeneous groups has a structurally
closed first result. A candidate can coexist with leaks. The 63 distinct
application-indexed owner/side/name keys support at most four targets each.
No credit. End this three-round investigation and move to constant receivers.

### 364 — Constant-start dispatch and constructor incidence

Among 128/116/36 targets, screen relative first components against nested
names anywhere in the recorded inventory, including pending autoloads and
noncanonical bindings. Require each canonical prefix before source lookup.
Possible shadowing accounts for 66/65/24 (an overestimate, not lexical
resolution), unlocated 25/19/4, gem 28/23/5, app 3/3/1, other 1/1/0 and
mixed 5/5/2. Independently 52/41/6 direct and 13/13/4 continued targets have
at least one initial new. The rest split into 35 direct and 28 continued.
Next test constructor ownership for those 65. A class can override new to
return an unrelated object. No type or review credit from spelling.

### 365 — Recorded constructor owners

Screen relative roots against lexical owner prefixes and recorded ancestors
(including pending and noncanonical names). This approximates lexical scope.
Stop at the first new entry, including undef. Of 65 targets, 15 reach a
source-less Class#new entry (10/10/2 direct, five continued), 24 have an
opaque implementation, 21 a gem source, one another source, three potential
shadows and one missing. Eight continued targets also have non-new paths.
The largest shared recorded source key covers 19. Source-less does not
establish native identity or exclude later changes. No waiver. Defer each
subgroup below 40. Test whether constructor checks can be shared across
the full graph beyond this restricted sample.

### 366 — Constructor review versus result evidence across 3,934 targets

With the 393 payments fixed, 27 of 1,673 path review tokens name new
(0/3/1/23 by app). None is paid. Waiving all 27 adds zero. These tokens
are path steps, not the 898 direct sites. Ordinary-new premises already
occur on 76/73/34 targets. External-constructor stops occur on 62/51/9.
Replacing just those stops with hypothetical successful inputs removes the
last stop on 52/41/6 and adds at most 46/35/3 after closure, unchanged by
also waiving the reviews. Keep other stops, gates and payments intact.
No type compatibility is asserted. End the constructor series after three
flat rounds. Next examine entry arguments across the residual population.

### 367 — Application-side argument supply for entry-dependent targets

Across the 575 entry-dependent targets, match lexical destinations in app
method bodies to unique definitions and bind actual arguments. Rank evidence
per formal by boundary syntax, other expression, literal, default, unsupported
shape, then absence. Require the same rank across entry roots. Counts are
7/7/2 with params, request, cookies, session or ENV syntax, 56/56/16 other
expressions, zero literal rank, 3/3/1 defaults, 44/44/26 unsupported,
460/460/206 absent and 5/5/4 mixed. A matched call need not dispatch there.
Absent includes unknown receivers and ambiguous bodies and cannot establish
external origin. Next look for compatible app calls beyond lexical resolution.
No credit.

### 368 — Shape-compatible supplies beyond lexical receivers

Search all calls in the scanned application input by name, including new
for instance initialize. For the 460 absent targets from 367, require an
actual argument for every entry root. At least one root lacks even a name
match for 187/187/65. Another 61/61/38 lack a supported actual binding.
Among the remaining 212/212/103, four have only literal calls for every
root. For 86/86/36 each non-literal-only root has one syntactic call.
The remaining 122/122/64 have multiple same-name calls for at least one
non-literal-only root, including incompatible calls. A different receiver
can supply all apparent matches. No dispatch or type credit. Next measure
fixed-payment closure after hypothetically supplying those roots.

### 369 — Supply-only ceiling at the unchanged 393 decisions

The 212 targets with actual candidates share 190/190/89 distinct formal
roots. Replace only entry stops on those roots with optimistic inputs.
Keep every other dependency, including gates. The increase is bounded by
209/209/100, comprising 189/189/88 roots and 20/20/12 downstream targets.
None is outside the 212. Of the remaining three, one closes with all reviews,
another with reviews and external contracts, and one still does not close.
These are diagnostics, not supplied types. No waiver or guard credit.
End the three flat entry rounds. Next compare propagation beyond supplied
roots across boundary families to identify where shared evidence can scale.

### 370 — Retrospective and joint evidence floor

At fixed 393 payments, replace target stops only, keeping every gate and
source unless explicitly granting its review or external contract. These
are structural relaxations, not free evidence. Triples are all, action
returns excluded, and currently untyped.

| Family granted alone | Directly edited targets gained | Other gains | Lost if omitted from full relaxation |
| --- | --- | --- | --- |
| Entry | 548/548/236 | 34/34/19 | 632/632/282 |
| Send stops | 505/438/152 | 18/16/5 | 861/783/322 |
| Local | 366/356/149 | 21/21/8 | 533/521/249 |
| Other stops | 0 | 0 | 37/28/16 |
| Reviews | 0 | 120/118/59 | 825/795/341 |
| Contracts | 0 | 50/50/15 | 391/379/129 |

All target stops together add 1,480 directly and 75 beyond. All six
families add 2,444, leaving slack of 199 over the required 2,245.
Of these gains 782/753/332 require multiple families. Thus at least
583 joint targets are needed within this fixed graph and payment model.
The omission columns overlap. This is not a lower bound for alternate
graphs or payments. Rounds 361–370 made no score progress. Shift from
single families to the exact combinations needed by joint targets.

### 371 — Minimal combinations of evidence families

Replay all 64 subsets at fixed payments, retaining every inclusion-minimal
subset per gained target. All 782 joint targets have a unique minimal subset
in this graph. Two families suffice for 732/705/303, three for 47/45/26
and four for 3/3/3. The largest exact subsets are reviews and contracts
296/285/92, reviews and send stops 238/232/101, send and local stops
57/56/37, and reviews and local stops 57/57/32. Each remaining subset
covers fewer than 40. With slack 199, at least 335 of the first two groups
combined are necessary, including at least 97 from the first and 39 from
the second. This does not imply that one review or contract suffices per
target. Next distinguish same-call review and contract requirements from
independent upstream requirements in the first group. No score change.

### 372 — Where the unpaid review and contract meet

Trace unpaid prerequisites of the 296 joint review/contract targets, cutting
at the unchanged paid set. Recover each review's request and step. For
145/138/35 one unpaid contract supplies the receiver for the sole unpaid
review at step zero. Another 114/113/38 have all unpaid reviews on paths
rooted at unpaid contracts and all unpaid contracts represented, but not
that simple pattern. Partial matches cover 24/22/10, disjoint paths 10/9/6
and memo checks 3/3/3 (classified first). The external result and the
next send are distinct operations even on a shared path. No merged cost.
Next measure reusable contract and first-message pairs for the 145.

### 373 — Distinct checks versus fanout on the first message

The 145 targets use 75 unpaid app-specific contracts and 141 distinct
unpaid reviews. Group by app, contract and first message: 95 groups.
Of these, 76 have one review supporting 80/78/24 targets. The other 19
have 65 reviews supporting 65/60/11 targets (maximum 16 in one group).
Even if one review sufficed per group, only 46 reviews could be saved.
This is a hypothetical cost bound, not 46 derived types. Receiver classes,
arguments and late changes can differ. Contracts remain separately priced.
No waivers. After three flat rounds move to the 238 review/send targets
and test whether a blocked value feeds the reviewed receiver.

### 374 — Receiver paths behind joint send and review requirements

Trace the 238/232/101 exact send-stop and review targets back to unpaid
requirements. For 191/187/77 every unpaid review lacks a mapped receiver
root and the only stop kind is receiver. For 14/14/8 each unpaid check
starts directly on a stopped row. One starts on a row with a source path
to a stop. Another 32/30/16 mix states. Exclude gates and free-result
links from forwarding: knowing a receiver never identifies the return.
No score credit. Next test whether the 191 unmapped cases share the same
call occurrence for the receiver stop and review, using request indices.

### 375 — Stop and review occurrence identity

For each unmapped receiver stop, verify the projected edge is the same
object as the linked edge in request order. Match the unpaid terminal
review by target, request index and message step. All 191 targets have
every such terminal review. For 122/120/48 there is just one (121 distinct
tokens), for 5/5/1 multiple terminals, and for 64/62/28 additional path
steps. In the single group 64/64/18 have a call expression as receiver,
31/29/20 a local read, and 27 other syntax. Matching obligations by
occurrence establishes neither dispatch nor return type. No cost change.
Next inspect the 64 call-expression receivers for the missing producer.

### 376 — Missing producers at single review occurrences

Rebuild the four syntax graphs and compare the 64/64/18 nested receiver
expressions against the test definition inventory. Lexical lookup finds
no matching name in 39/39/4. Block calls account for 14/14/11 (11 without
a lexical destination, two app paths and one opaque). Eight gem aliases
have a different original name. One each has no chain, opaque lookup or
safe navigation. Missing lookup cannot exclude dynamic dispatch. No
subgroup reaches 40 and rounds 374–376 added zero. Move to the 57 targets
requiring both local and send stops, testing overlap within a method body.

### 377 — Method overlap of local and send stops

For the 57 exact local/send targets, trace uncut stop edges and require
identity of the recorded expression inside a unique lexical method body.
All stops share a body for 36/35/25, only some overlap for 4/4/3, and
12/12/6 have disjoint bodies. Five complex-store cases lack attribution.
Even within the 36, expression plus receiver is the largest pair at 14.
Co-location need not mean a common value. A single-body treatment covers
only 36 confirmed cases, with five unresolved. Defer and inspect the other
57 targets requiring both local evidence and reviews. No score change.

### 378 — Local producers and review paths

Reuse the unpaid receiver walk with the local family. For 34/34/16 of
57 targets every unpaid review starts directly at a locally stopped row.
These divide into local binding 11, memoization 11, container four, complex
store four and expression four. Another 20/20/14 mix path states and
3/3/2 have separate paths. No subgroup reaches 40. No review waiver or
score credit. Next measure reuse of individual missing inputs across
family combinations, counting distinct targets rather than paths.

### 379 — Cross-family reuse and private input floor

Trace all 2,444 hypothetical gains, stopping at paid nodes. Identify
unresolved inputs by app and review/contract key or projected row and
stop edge index. Deduplicate paths and check each target's families against
all 64 relaxations. Of 3,738 inputs, 201 span multiple family combinations
and touch 409/402/181 targets. The largest individual input touches 26.
Among joint targets 660 of 782 have at least one input unique to that
target. Across all gains 1,995 have a private input, leaving at most 449
from shared inputs alone. With 199 omissions, at least 1,796 private-input
targets must be addressed at fixed payments. This is not a decision count:
distinct edges can share a proof rule. Next audit which rules would have
to cover those private inputs rather than seeking repeated graph keys.

### 380 — Retrospective and minimum private evidence

Rounds 371–380 did not change the score. At fixed 393 payments, 1,995
targets (1,890 excluding action returns, 780 currently untyped) have 3,169
private inputs. Drop the 199 targets with most such inputs to get a lower
bound of 2,299 remaining inputs across at least 1,796 targets. Repeat the
omission independently per family. Rows overlap and bounds do not add.

| Private family | Targets | Minimum targets | Minimum inputs |
| --- | ---: | ---: | ---: |
| Send | 683 | 484 | 484 |
| Reviews | 678 | 479 | 602 |
| Entry | 471 | 272 | 272 |
| Local | 351 | 152 | 152 |
| Contracts | 127 | 0 | 0 |
| Other | 23 | 0 | 0 |

Of 1,272 private path checks across 677 targets at least 601 checks on
478 targets must be addressed. These are projected obligations, not
independent decisions. A proof may discharge many. Move from matching
individual graph inputs to testing whether uniform dispatch conditions
cover private path checks, starting with path depth and receiver evidence.
No change in accounting, assumptions or runtime defaults.

### 381 — Depth and root availability of private path checks

The 1,272 checks consist of 773 first steps on 677/650/262 targets and
499 later steps on 284/270/122 of them. Even allowing 199 omissions, 85
targets require later steps. First-step roots are structurally available
for five base, 32 paid-dependent slot and 67 paid contract checks. The
remaining 669 comprise 202 open slots, 274 open contracts and 193 unmapped
roots. Structural availability is not receiver class evidence. At unchanged
payments, optimistically waiving only private first steps adds 22/22/12;
waiving every private step adds 79/78/41. No actual waiver. Next inspect
the 57 incremental targets for evidence across successive calls.

### 382 — Intermediate returns in the 57 later-step gains

For each later private check in the all-minus-first waiver difference,
inspect the preceding message, never the terminal result. Among 62
app/name pairs, 36 have opaque entries, 14 multiple locations, ten one
location without a matching explicit definition and two a matched body
ending in another call. Every target has at least one opaque, multiple
or unmatched predecessor. A global name scan cannot establish dispatch
or a return class. No waiver. Next test whether the graph itself carries
independent intermediate value rows for the wider 284 later-step targets.

### 383 — Intermediate expressions absent from output rows

Rebuild all four graphs and match each later private review to the
preceding call node by identity. Instrument edge emission to record each
call expression used as an output. All 499 checks on 284/270/122 targets
map to a predecessor, spanning 444 distinct syntax nodes. None emitted
an output row for that expression through the instrumented edge builder.
Syntax reuse does not imply a shared runtime value. Rounds 381–383 added
zero. End name and path screening. Next test a representation change for
B: retain intermediate results as auxiliary rows, with no target credit,
no implicit type transfer from a receiver and no waived checks.

### 384 — Intermediate check proposals in B

Add 499 auxiliary results indexed by request and step, keeping repeated
syntax separate and excluding all auxiliary rows from the 3,934 targets.
Receiver links are availability only. No terminal return rule is assumed.
The unseeded table removes all 499, retaining 790 candidates, 408 logical
guards, 525 open inputs and 448 supported original slots. As a separate
sensitivity test propose checks on six conversion names. This retains
11 auxiliary candidates with 11 extra logical guards and 11 extra open
inputs across paths for 10/9/7 targets. Each supports only itself. The
original candidate map is identical in both runs. No checks installed.
Defer conversion checks. Next measure the ceiling for guarded terminal
outputs with independent anchors, avoiding any receiver-to-result copying.

### 385 — Independent anchors on terminal rows

Inspect 889 rows with nonempty path requests (excluding memo-only checks),
677 with private path checks and 284 with later private checks. Keep
GuardTable's independent literal or transfer anchors. Remove any target
requiring a guard outside the tested subset, even at joins. Figures below
are logical guard candidates, supported rows and supported rows outside
the fixed paid closure. This is a subset of existing B support.

| Scope | All candidates | Exclude nil-only | Single-exit built-ins |
| --- | --- | --- | --- |
| All path terminals | 159/174/138 | 77/80/70 | 32/31/31 |
| Private | 131/127/127 | 62/59/59 | 28/25/25 |
| Later private | 46/45/45 | 34/33/33 | 15/14/14 |

The 70 outside are 70 excluding action returns and 29 currently untyped.
The narrower 31 are 31 and nine. These hypotheses can reject legitimate
values. No checks installed or credited. Next inspect the 70 for placement
and contradictory exit evidence across all producer kinds.

### 386 — Placement audit for the 70 outside targets

69 distinct logical checks would be required: 31 single-exit method
results, 27 outside the simple exit model, two parameter entries and
nine fields requiring write coverage. For the 31 results, 26 have possible
nil or false outside the proposed set and five still have unknown exits.
No definite incompatible non-falsey literal was identified by this screen.
Unknown expressions conservatively include nil and false, so these are
risks, not witnessed rejections. One target depends on both a risky and
a nonlinear result. Zero targets have every guard validated here.
No installation. End the three flat rounds on path-specific B checks.
Next examine a broader question: how much of the full guard table depends
on losing short-circuit alternatives, before considering any new checks?

### 387 — Short-circuit left operand sensitivity in B

On a separate four-app scan, tag left contributors of && (60/59/18 rows)
and || (72/70/45). Filter existing anchors and transfers to falsey or
truthy values respectively, splitting bool, leaving unknown leaks and
right alternatives intact. This is a sensitivity analysis, not a proof
of reachability. Relative to the unfiltered replay, 26/26/7 candidates
change, one disappears (1/1/1), none appear. Candidates 790 to 789,
logical checks 408 to 407, leaks 525 to 524, support 448 to 447. Losing a
candidate explains the lower count, not a waiver. No baseline changes.
Next test whether unresolved left inputs can reject legitimate falsey
values when right-hand anchors are the only evidence.

### 388 — Falsey exposure on right-only anchors

Pair the two operands by emission occurrence. Require an unresolved left
input, every anchor or transfer on the matching right, and no outer truthy
filter on that left path. In the 789-candidate sensitivity table four
guards (4/3/2) exclude nil and none exclude false under this screen.
Their combined dependency footprint is 5/4/2, including the guards.
This is possible exposure, not evidence that the left returns nil. The
screen omits mixed anchors and is narrower than the exit audit in 386.
Defer below 40. Next examine the other direction: falsey left alternatives
discarded by || and whether right-side fallbacks have independent anchors.

### 389 — Independent fallback syntax on disjunctions

Pair left and right contributions by occurrence and inspect the right
expression with the literal syntax recognizer. Of 72/70/45 rows, nine
have matching literal-backed fallbacks throughout: eight still require a
guard (8/8/4) and one is pruned. Of 61 without this syntax evidence, 48
are pruned, ten require guards and three survive without their own guard.
Two mixed rows require guards. Right-side evidence cannot constrain an
unknown truthy left value. No added derivations. Close the three flat
short-circuit rounds. Next review B across the entire table, separating
support that depends on risky guards from independently retained support.

### 390 — Retrospective: withdrawal across the original B table

Replayed both fixed budgets. Outside excludes both derived and selected
targets (hence lower than the 298 outside derivations alone in 236).
Counts are hypothetical support, never additions to the score.

| Cumulative screen | Checks used | Supported | Outside without A | Outside with A |
| --- | ---: | --- | --- | --- |
| All | 408 | 448/410/137 | 281/267/93 | 282/268/94 |
| Remove 272 nil-only | 136 | 146/137/56 | 120/117/47 | 120/117/47 |
| Also remove 49 falsey risks | 87 | 96/90/45 | 74/72/36 | 74/72/36 |
| Only simple method exits | 8 | 8/8/5 | 8/8/5 | 8/8/5 |
| Require covered syntax | 0 | 0 | 0 | 0 |

Of the 87, 45 are outside the simple exit model, 13 parameter entries,
21 field checks and eight still have unknown exits. No evidence here that
all guards are unsafe. Rounds 381–390 added zero. Stop narrowing B by
syntax. Next revisit A at the level of an individual review obligation:
which missing conditions would have to be discharged together before an
actual waiver changes the fixed-budget score?

### 391 — A: exact unpaid checks on the fixed closure boundary

Reserve four decisions for the test definition tables. Keep the other
389 unchanged. Granting all reviews adds at most 120/118/59 to
1,292/1,020/259. Trace back from each gain until a known row or an
unpaid forced input. All boundaries contain only reviews. Twenty targets
require one check, 50 two, 17 three and 33 four or more. Across these
targets 270 distinct checks comprise 139 later steps, 72 first steps on
paid contracts, 33 on paid-dependent slots, 22 on slots awaiting other
reviews and four on structural base slots. Structural availability does
not assert a concrete class. The largest exact group, 44/44/25, requires
only first steps on paid contracts plus later checks. Next inspect the
contract producers for that group. No waiver. Even the all-review
counterfactual reaches only 1,412, still 2,129 below goal.

### 392 — Paid producers behind later reviews

Across 44/44/25 targets, inspect every unpaid review's root against the
test definition inventory. Nine distinct app/contract keys. By source,
13 targets use controller code, 13 CurrentAttributes, ten querying, six
other gem code and two unresolved. For 23/23/14 the recorded location
does not match a unique explicit def, 18/18/8 have other tail syntax,
one ends with a call and two remain unknown. No literal-only return
witness. A paid contract token carries availability, not an exact runtime
class. No waiver. Each subgroup is below 40. Next measure across all 120
whether any full review boundary can use independent receiver evidence
instead of assuming classes from the payment tokens.

### 393 — Independent receiver evidence at the waiver boundary

Screen all 270 unpaid requirements using literal-return syntax and the
zero-payment closure. Of 131 initial checks, 127 lack either route and
four carry only premise-dependent tags. No literal-only witness. Keep
139 intermediate results unknown rather than borrowing the root class.
Only 1/1/1 target has conditional tags throughout. 28/28/14 lack initial
evidence alone, 87/85/44 also need intermediate evidence, three have
conditional roots plus intermediate steps and one mixes all three states.
No waiver. Rounds 391–393 did not move the score. End this A screen.
Next quantify which existing structural gains actually carry complete
value evidence and what is missing when paid inputs are left symbolic.

### 394 — Value expressions inside the paid closure

Replay the unchanged 393 payments. Deduplicate repeated occurrences of
the same paid value within each expression. Skip review gates and stop
at each free result edge, whose receiver does not supply its return type.
Counts in all/action-excluded/current-untyped order after selection:

* Exact graph tags only 343/295/39 (all base, still subject to premises).
* One contract 381/229/37 or one paid slot 228/224/107.
* One symbol with nil 137/120/25 or other literals 17/12/3.
* Several paid symbols 68/26/11.
* At least one unknown conversion result 122/118/40.

The 140 contract, 172 slot and 69 result tokens occur in at most 85,
29 and 30 locations per token respectively, including joins. Tokens are
local to each app. These are structural dependencies, not verified types.
No added credit. Next inspect which result tokens need multiple inputs.

### 395 — How many distinct result holes remain per expression?

On the four fixed graphs, group the SymbolicResults.report block by
the count of distinct result tokens and the set of other token kinds.
119/115/39 expressions need one result: 68/66/22 use it alone (54
distinct result edges), 16/14/4 also carry literals and 35/35/13
also carry paid symbols, possibly with literals. Three more (3/3/1)
need two results. A single missing result does not imply a single
dispatch or a known type. All 122 already count toward the structural
score. Completing these expressions alone cannot increase it. Next look
outside the closure for reusable return evidence across unpaid inputs.

### 396 — Reuse ceiling for unpaid forced method returns

Replay the same 393 decisions and subtract their full Minimum closure.
Intersect the forced rows with eligible method targets outside it. For
each such root count distinct directly dependent rows that are neither
known nor forced. For each threshold grant all matching roots together,
close again and count eligible new targets excluding the grants themselves.

| Fixed app order | Unpaid forced returns | At least one consumer | Downstream | At least two | Downstream |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 228 | 26 | 13 | 2 | 0 |
| 2 | 296 | 38 | 21 | 2 | 1 |
| 3 | 63 | 8 | 0 | 3 | 0 |
| 4 | 239 | 7 | 0 | 0 | 0 |

The other 747 have no first step in this graph. Thus even perfect
return evidence adds at most 34/32/12 downstream with other evidence
fixed, including 1/1/1 from granting the seven shared roots alone.
This bound excludes the 826 root values themselves and says nothing
about new edges. Defer downstream reuse below 40. After three flat
rounds, switch to evidence for the roots themselves, starting with
the 249 complex calls. No waiver or guard credit.

### 397 — Shared self dispatch across recorded callback hosts

Run callback_hosts.rb with source, graph project, probe directory and
audit project per app. For each unpaid complex method return, inspect
implicit and explicit self calls across both instance and singleton
chains containing the lexical owner marker. Require agreement on owner,
name and source location across recorded hosts and all stopped calls.
A missing first definition, alias mismatch or opaque entry leaves a gap.

Of 249/197/79 targets, 135/130/57 need other receiver evidence and
37/37/5 have gaps. Recorded agreement covers 62/15/11 gem and 15/15/6
app targets. The 14 app-scoped definition groups have sizes 2x7, 3x2,
4x2, 5, 18 and 26. A subclass override can split a group. Unrecorded
hosts, dynamic definitions and block exits remain unknown. No waiver
or inferred type. Next examine the two largest groups together (44)
for common normal-return conditions and exceptional callback exits.

### 398 — Normal and explicit callback exits

Run callback_exits.rb with the same arguments as callback_hosts.rb.
Both largest groups (26 and 18) point to MimeResponds#respond_to.
Neither contains explicit control markers in the call subtree (return,
next, break, retry, redo, rescue, ensure or raise/fail/throw/exit/abort
sends). This does not cover indirect exits or the enclosing method.

Both pinned implementations discard the collector registration result.
After successful negotiation and media checks they call the selected
response if present. A bare registration with an empty variant table
can produce nil while another format runs a render callback. Unknown
formats raise. Across 44 targets, 19 have render tails only, 10 mix
standard response sends, seven include bare arms (four exclusively),
and eight include other sends or expressions. Thus no single tail rule
covers 40. Even the render-only subset needs actual lookup, callback
selection and result evidence. No waiver. Defer individual subsets.
Next screen the 135 non-self cases for shared receiver-producing paths.

### 399 — Producer reuse among non-self callback receivers

Run callback_sources.rb with the callback_hosts arguments. Follow
recorded local substitutions and the receiver spine to the first
lexical slot candidate or unresolved root. Preserve intervening send
names for classification only. They do not transfer a receiver type.

Of 135/130/57 targets, 33/32/27 reach 29 app-local slot keys.
26 keys occur once, two twice and one three times. Of 30 open slot
cases, 19 are direct and 11 have intervening sends. Of three in the
structural closure, two are direct and one still needs another result.
Shared keys cover just seven targets, with no proof of equal values.
39/37/13 start from constant syntax and 50/49/13 from unresolved
self sends (42 direct and eight through another send or more).
The remaining 13/12/4 include mixed paths and unhandled syntax.
No waiver. End the three flat callback rounds. Next ask across
families whether self sends missing a lexical slot have an inherited
producer in the recorded chains, including the 50 above.

### 400 — Retrospective and inherited producer screen

Run inherited_roots.rb with the callback_hosts arguments. For all 1734
eligible forced targets outside the paid closure, trace stopped call
expressions through recorded substitutions and receiver sends to a
self call. Compare the first definitions on all recorded host chains
against the lexical owner and the projected graph. This includes module
and override candidates. It does not prove the actual dispatch.

1307 have no such mapped root, 268 have lookup gaps, 35 are local and
42 mix categories. Among the uniform remainder, 63 direct and 11
intermediate gem roots lack graph rows, as do three intermediate app
and one other intermediate root. Four reach open rows. Counting any
matching edge even in mixed targets adds one closed row. All five
need another send. No direct graph source, waiver or new type.

Rounds 391–400 moved neither 1296 nor the 2245 deficit. Even granting
all unpaid reviews yielded only 120 potential gains. Shared lookup
does not supply return evidence, and 122 existing structural gains
still contain unknown result expressions. Stop inherited slot reuse.
Change the question to whether independently authored return contracts
can constrain multiple unresolved expressions at once, including
those outside the closure. First count actual contract availability
without reading generated product types, separating type assumptions
from dispatch and charging neither as free evidence.

### 401 — Independent package signature inventory

No .rbs files in the four fixed application source trees. Run
package_returns.rb with source, graph project, probe directory, gem
root and audit project per app. Consider recorded gem methods with
matching actual names and a readable implementation under a package
lib directory. Search only that package's sig tree. SignedInputs
requires concrete return syntax for every recorded overload of the
owner, side and name. These are candidates, including tool packages,
not proof of activation, type validity or argument compatibility.

| App order | Package roots | With sig | Files | Unmapped method records | Matching keys |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 99 | 5 | 134 | 532 | 1338 |
| 2 | 107 | 5 | 134 | 556 | 1338 |
| 3 | 187 | 12 | 535 | 408 | 2184 |
| 4 | 152 | 10 | 509 | 970 | 3112 |

No package parse failures. Unmapped includes paths outside lib.
Counts repeat across applications. This screen excludes core and
external signature collections. Product labels only mask final sets.

Among unpaid forced targets, 95/92/51 have at least one mapped
outer stopped call sharing a selector with this inventory. Of those,
93/90/50 include a non-self receiver. Zero have a matching self
definition agreed across recorded hosts. No type assumption or
dispatch waiver added. Next check recorded implementation owners
for non-self candidates and quantify unrelated name collisions.

### 402 — Package selector collisions and receiver evidence

Run package_dispatch.rb with the same inputs as package_returns.rb.
All 93/90/50 non-self targets have at least one matching selector
also recorded on an owner or side outside the signed index. This is
a name collision screen, not proof that another owner is reachable.
Try simple constant spellings on the singleton side and expression
class candidates on the instance side. Constants remain conditional
on lexical resolution. Keep unknown members and require a source
location and matching method name at the first definition.

72/69/43 have only unknown receivers, 14/14/2 only opaque first
definitions, 6/6/4 lack a recorded chain and 1/1/1 combines opaque
and unknown. No matched owner and no confirmed exclusion of all
signed owners. For example Shop.price and a string's price can
share a name while only the singleton method has a signature.
No credit. Next separate signatures belonging to tool dependencies
from application dependencies using the fixed application lockfiles.

### 403 — Registry package versions in the fixed application locks

Run locked_returns.rb with the package_dispatch arguments. Require an
installed directory basename matching a GEM spec including platform.
Git and path specs are outside this filter. This checks membership,
not activation or application use. Of 7972 keys, 814, 814, 1660 and
2588 remain (5876 total). All discarded keys are from rbs 4.3.0,
524 per application. The fixed locks list other RBS versions.

Selector overlap drops from 95/92/51 to 69/66/37. Non-self drops
from 93/90/50 to 68/65/36. All 68 still have a name collision.
51/48/30 have unknown receivers, 10/10/1 opaque definitions, 6/6/4
missing chains and 1/1/1 mixed unknown and opaque. No self match or
confirmed non-self match. No type or dispatch premise added. After
three flat rounds end package signature screening. Next ask whether
Ruby syntax alone supplies normal results outside the current closure
when an opaque call occurs in a discarded value position, including
assignment expressions. Screen all exits before crediting any target.

### 404 — Discarded send results and explicit returns

Run syntax_exits.rb with source, graph project and audit project per
app. On 826 unpaid forced method returns, take the last expression,
expand conditional and case arms (including nil), use the RHS for
plain setter expressions and include every syntactic return in the
body, even in nested scopes. This is a screen, not a proof of control
flow, reachability, argument defaults or nonlocal exits.

81 bodies contain setter syntax anywhere. Of those, 64 still have
a send among exit expressions and 17 have other unresolved syntax.
Without setters, 541 have sends, 170 other unresolved syntax, 30/30/1
only container-inclusive literal tags and 4/4/0 only scalar tags.
Three scalar bodies end in case expressions with string arms, one
with possible nil. The fourth ends in true with a nested false return.
A setter returning its RHS cannot eliminate a preceding conditional
return of an unknown call. Even the combined literal screen covers
only 34 direct targets. Record and defer below 40, with no new credit.
Next classify the 187 other unresolved exits by the outer expression
that still requires evidence, beyond the current graph stop labels.

### 405 — Results hidden by compound expressions

Run syntax_exits.rb as above, then with EXPAND=1. Among 187/179/93
other bodies, 55 have logical and/or tails, 43 include begin and 40
have outer conditional stores. The latter count excludes two stores
revealed by expansion. Keep both logical operands, including the
previous value for conditional assignment. For begin use the else
tail if present on success, plus every rescue arm. Ignore the ordinary
ensure value while retaining explicit returns from the whole body.

132/126/70 now include sends: 81/76/43 have only sends left after
literal tags, 40/39/21 also require the previous value and 11/11/6
require other evidence. Of the remaining 55, only 1/1/0 reduces to
literal tags alone. These are syntactic alternatives without a proof
of reachability or truthiness. No credit. Next measure how many of
the 81 require several distinct result sources versus one hidden send.

### 406 — Distinct result occurrences after expansion

Run syntax_exits.rb with EXPAND=sites. Deduplicate by source span per
definition across implicit tails and explicit returns. Count result
expressions only, excluding nested arguments and receiver evaluations.
Among the 81 hidden-send targets, 15/14/9 have one site and 66/62/34
have multiple sites. Counts for 1, 2, 3, 4, 5 and 7 sites are 15, 38,
18, 7, 2 and 1 respectively (190 occurrences). Only three multi-site
targets use a single selector throughout. Even those can have different
receivers. Occurrences are neither necessary decisions nor proof that
each alternative executes.

Across all 826, another 520/452/154 have one already visible result
site and no remaining nonliteral alternatives. Three flat syntax
rounds end here. Switch to B: among the combined 535/466/163, measure
independent type constraints from downstream consumers for a possible
result check. Do not use the same expression as its own type witness.
No checks installed, new assumptions or score change.

### 407 — Independent anchors at downstream joins

Run consumer_anchors.rb with the syntax_exits arguments. Follow only
GuardTable value links to transitive users. From these walk back to
raw tags with the original target blocked throughout, including cycles.
Do not import an already propagated tag. A tag on another input is
a hypothesis for B, never a constraint proving equal branch types.

Of 535/466/163 single-site candidates, 499/430/143 have no other
recorded value user. 27/27/16 have users but no independent tag and
9/9/4 have nil only. Extending classify to every eligible forced target
outside Minimum.close at the same payments yields the following:

| Result | All | Without actions | Current untyped |
| --- | ---: | ---: | ---: |
| No other value user | 1576 | 1487 | 619 |
| No independent tag | 132 | 132 | 63 |
| Nil only | 18 | 18 | 6 |
| One non-nil family | 8 | 8 | 2 |

Defer the eight. No guard installed or new credit. Next look for
consumers outside the value graph where the result is used as a
receiver, starting with the 499 and keeping lookup uncertainty.

### 408 — Direct receiver consumers outside value links

Run result_consumers.rb with source, graph project, probe directory
and audit project per app. Scan indexed method bodies for an outer
send whose receiver is itself a call. Of the 499 without another
value user, 413/364/106 lack this name pattern and 48/28/13 have
only an unconfirmed spelling. For self calls require agreement across
recorded hosts. For constant calls use the spelled singleton owner,
excluding constructor rewrites. Check owner, side, actual name,
unique definition and exact probe file and line in both cases.

30/30/18 have one distinct consumer selector and 8/8/6 have several.
This conditional screen does not resolve block rebinding, constant
lookup, aliases, missing hosts or runtime dispatch. A consumer name
does not prove a class. Defer these 38 below threshold, with no new
guards or credit. Next test whether local storage between production
and use exposes additional consumers missed by direct nesting.

### 409 — Local stores between production and receiver use

Compare result_consumers.rb in default, MODE=wide and MODE=strict
modes on the same 499. Wide pairs a plain local assignment from a
call with a later same-name receiver read in source order. This
deliberately includes shadowing and overwrites. A block parameter
can supply an unrelated value even when the spelling agrees.

24 targets have this name pattern. Ten match a recorded producer
location, two already matched directly and eight additional (8/8/5).
Strict requires one top-level plain store, a top-level use at depth
zero, and rejects competing writes and nested blocks or definitions.
Two name patterns remain and neither matches the recorded producer.
This does not cover arbitrary aliases or prove dynamic behavior.

No guard, assumption or credit added. Three flat B rounds end the
consumer search. Next quantify how much of the total deficit would
remain even with complete evidence for all method returns, keeping
the other inputs and the decision set fixed. Separate root grants
from downstream gains to guide the next question.

### 410 — Retrospective and fixed-payment family ceilings

Run family_grants.rb with source, graph project and audit project
per app. Replay 174 slot, 146 external and 73 review decisions once.
Grant perfect evidence simultaneously for every open eligible target
in each selected family, then close the existing graph. Count every
grant directly even when another grant would have implied it. Extra
counts only other families, unlike the forced-root experiment in 396.
The 174 paid targets and 11 missing targets remain outside the score.

| Perfect evidence | Direct | Extra | Hypothetical total | Short of 3541 |
| --- | ---: | ---: | ---: | ---: |
| Returns | 1331 | 13 | 2640 | 901 |
| Parameters | 818 | 12 | 2126 | 1415 |
| Fields | 304 | 5 | 1605 | 1936 |
| Returns and parameters | 2149 | 15 | 3460 | 81 |
| Returns and fields | 1635 | 12 | 2943 | 598 |
| Parameters and fields | 1122 | 3 | 2421 | 1120 |

Returns alone give 2640/2257/734 and returns with parameters give
3460/3077/1099. None enters the actual score. Under this fixed
replay only 208 of 2453 open eligible targets may remain unresolved.
Of 452 forced parameters with no visible caller (235) or unsupported
parameter shape (217), at least 244 must be covered even if every
other open target succeeds. This necessary coverage condition does
not bound other decision sets or require 244 individual payments.

Rounds 401–410 left 1296 unchanged. Package signature overlap failed
owner verification. Syntax and consumer anchors could not recover
enough types. Change the question to joint coverage at method entry:
how many of the 452 belong to the same signatures, and can one
independent entry contract constrain several parameters and stores?
Keep guard counts separate and unknown callers open.

### 411 — Entry concentration and direct parameter stores

Run entry_stores.rb with source, graph project and audit project per
app. At fixed payments the 452/452/200 forced parameters from 410
group into 323 app-local signatures. Width counts only these targets:
230 singles, 66 pairs, 22 triples, three groups of four and two of
six. Even perfect evidence for all 93 wider groups covers 222/222/109.
At least 22 of the singles must also be covered to reach the necessary
244. A signature group is not a unit of payment.

Screen plain instance variable writes from a same-name local read
in a unique instance method body. Eleven parameter targets match,
eight in wider groups. This syntax may include rebound or shadowed
locals. Nine open fields match. Granting all 452 together in the
unchanged graph adds 32/32/18 beyond those grants: 23/23/11 other
parameters, these nine fields (9/9/7), and no returns. The 23 were
counted directly in the all-parameter experiment in 410. Field identity
overlap does not prove an individual causal link. Defer the sub-40
store route. No new assumption, guard or score credit. Next separate
the 230 singles by entry shape and independent default evidence, keeping
explicit supplies and unobserved callers open.

### 412 — Entry evidence for single-target signatures

Run entry_shapes.rb with the entry_stores arguments. Among 230/230/91
singles, 178 are required positional parameters, four required
keywords, 15 rest, three keyword rest, two block and 28 optional.
Use calls in indexed bodies with matching selector (new for instance
initialize), then Binding.match. This does not establish dispatch.

Among the 182 required parameters, 81 lack a same-name call, 13 have
no accepted layout, 86/86/29 include an unclassified actual and only
2/2/2 have one literal class across accepted layouts. Of 28 defaults,
eight lack named calls, two lack accepted layouts, seven have only
omissions among matches and eleven have unknown evidence when comparing
explicit supplies and defaults. None establishes agreement with all
explicit callers. Even a literal default can be overridden by nil.
Neither omitted arguments nor unknown callers justify an entry type.

Defer the default subset below 40. No added credit, guards or
assumptions. Next test the 86 unknown-actual candidates against
recorded dispatch, separating actual producer evidence from unrelated
same-name calls and preserving unobserved callers.

### 413 — Recorded dispatch for required single-target entries

Run entry_dispatch.rb with source, graph project, probe and audit
project per app. Reproduce the 86/86/29 targets in 412, comparing
accepted bindings to recorded self hosts or spelled constant receivers.
Require owner, side, actual name, file and line. Keep constructor
forwarding separate. Of 366 target-call pairs, 42 match, 23 point
elsewhere, 196 need receiver evidence, 30 have lookup gaps and 75
require constructor reasoning. One matched actual has a literal tag
and 41 do not. These are pairs, not distinct calls or decisions.

Ten targets have only matches among accepted bindings, three also
have unknown routes. Together these 13/13/5 are below 40. The other
73 lack even a conditional match. A known same-name actual on another
owner cannot fill an unknown argument. Unseen callers and late
changes remain open. No new credit, checks or assumptions. Three
flat rounds end the single-entry route. Next ask about the 222
parameters in wider groups: how much joint evidence can come from
one call supplying several actuals, preserving separate type costs?

### 414 — Joint explicit supplies within one call

Run joint_entries.rb with the entry_dispatch arguments. Index all 93
wider signatures (222/222/109 targets). 56 have a same-name site
(132/132/79), 39 an accepted layout (91/91/52). Require at least two
targeted actuals in a single accepted binding before taking unions.
Defaults and arguments from separate sites cannot complete a pair.

35 signatures have joint supplies (79/79/43 explicit targets). Of
these, 22 need receiver evidence (52/52/31), four need constructor
reasoning (8/8/4), six have lookup gaps (13/13/5) and three have a
recorded match (6/6/3). Categories can overlap in general. Two
signatures have a pair of literal tags, only one with recorded match
(2/2/2). A second matching signature has a single literal tag.
Neither one site nor recorded agreement excludes unknown callers.
No added type assumption, waiver, guard or credit. Next examine
receiver evidence at the 22 signatures without merging actuals from
different calls.

### 415 — Receiver roots at joint entry sites

Run joint_entries.rb as in 414. Inspect each unknown receiver,
following a single earlier plain local store as a syntactic candidate.
Keep ambiguous stores, nested scopes and unknown calls unresolved.
Field routes appear for 21 targets, other explicit sends for 19,
implicit or explicit self sends for four and formal reads for four.
Routes can overlap. A lexical slot need not exist in the graph.

Partition by whether any candidate reaches the paid closure. Of
52/52/31 targets, 12/12/7 have no candidate slot, 30/30/17 have
candidates only outside the closure and 10/10/7 have a closed route.
The latter have a paid slot symbol (four), a nullable symbol (four)
or an unknown conversion result (two). None has independent literal
evidence. No new finite receiver, waiver or guard. Defer these
subgroups. Next examine the 37 wider signatures (90 targets) without
a named site in indexed bodies for registration or forwarding syntax
that identifies a potential caller outside those bodies.

### 416 — Outside callers for wide entries

Run entry_routes.rb with the entry_stores arguments. For 37 wider
signatures (90/90/30) without same-name calls in indexed bodies,
scan Ruby, Rake and extracted ERB under app, config and lib. Include
direct literal selector references to registration and forwarding
calls and constant-spelled job sends. No Ruby parse failures. The
ERB extractor skips unparsable fragments as a group per template.
No template evaluation, dispatch verification or serialization proof.

24 signatures have an accepted layout: 16 ERB (38 targets), five
possible job transfers (11) and three other Ruby (12). Seven have
only rejected shapes (16), six no hit (13). Four signatures also
have ordinary literal mentions, no recognized direct registrations
or reflective transfers. Requiring two explicit targets per site
leaves 36/36/14 ERB, 11/11/3 job and 12/12/6 Ruby. Literal pairs
cover just 7/7/0 across them. Unknown callers remain open.

No assumptions, guards or score credit added. All individual routes
are below 40. Three flat rounds end wider entry search. Next change
the question from reconstructing callers to what existing executable
entry checks already guarantee on normal continuation, across all
open parameters. Separate a checked local from its original input.

### 417 — Input versus continuation after existing checks

Run entry_continuation.rb with the entry_stores arguments. Reuse
EntryChecks for nominal predicates and first-statement rejection
patterns across all 818/818/358 open eligible parameters. Assign each
target its first applicable category in this order: rejection syntax
1/1/0, leading unless with early return 1/1/1, other nominal syntax
23/23/19, constant case arms zero, protocol query 2/2/1, presence
query 28/28/23, selected conversions 25/25/18, none 738/738/296.

Even if the predicate and raise have standard behavior and the local
still denotes the input, rejection narrows the continuation only.
An early return on mismatch may complete normally for an unrelated
type. Later checks can inspect a replacement value. A conversion
does not imply the receiver has its result class. No caller exclusion,
guard installation, type assumption or waiver. Defer 25 nominal
candidates. Next examine whether argument packing itself guarantees
container classes for rest and keyword-rest entries independently of
who called, separating shape from element evidence and block capture.

### 418 — Captured values and ordinary formals in the same signature

Run formal_capture.rb with the entry_stores arguments across all
818 open parameters. Rest locals have array shape (16/16/10),
keyword-rest locals hash shape (12/12/9), block locals Proc or nil
(5/5/0). These do not specify rest element types, keyword values
or block signatures. Keyword keys need not all be symbols. A packed
array is not the type of each positional argument. Granting complete
evidence for all 33 at fixed payments adds zero downstream targets.
This extends the earlier 268 and 337 screens to the full open cohort.

The same signatures contain 43/43/18 other open targets stopped at
parameter shape: 37 required positional, three optional positional
and three optional keyword. No new credit or guard. Defer the 33.
Next test independent binding of those 43 without treating captured
values as ordinary inputs or assuming every call omits optionals.

### 419 — Fixed arguments alongside captures

Run sibling_binding.rb with the entry_dispatch arguments. Map ordinary
positionals and explicit keyword pairs separately from captured
surplus. Keep omission distinct from an explicit nil. Reject splats,
forwarding arguments, post parameters, dynamic keywords and uncertain
keyword-to-hash conversion. A mapping is conditional on normal entry.

Of 43/43/18 open siblings, 27/27/8 have no named call in indexed
bodies and 4/4/1 have no accepted layout. Of 12/12/9 with a layout,
two have only omissions and two have unknown receivers with unknown
actuals. Seven have a recorded location match but unknown actuals.
One has a matched string, another unresolved lookup and a symbol
sent to a different implementation. No complete caller evidence or
new credit. Defer this route below 40. Next quantify how many of
the 818 parameters could even receive explicit argument evidence in
indexed bodies, across all layouts supported by either binder.

### 420 — Retrospective and explicit supply ceiling

Run explicit_ceiling.rb with the entry_dispatch arguments. Combine
Binding.match and SiblingBinding.bind over indexed bodies. Among 818
open parameters, 33 are outside ordinary binding, 175 lack a named
call, 35 lack an accepted layout and 22 have omissions only. Of the
553 with at least one explicit supply, 194 lack a location match for
that supply, 336 have matches without a literal and 23 have at least
one matched literal tag. One tag does not cover all callers.

Replay the same 393 decisions. Grant all 1635 open eligible returns
and fields, plus the following nested parameter sets. Close once,
excluding paid targets and missing rows. Extra counts parameters
not already granted, so the 12 from round 410 are never double counted.

| Explicit supply screen | Granted | Extra | Total | Gap | Of 452 forced entries |
| --- | ---: | ---: | ---: | ---: | ---: |
| Any compatible name and shape | 553 | 0 | 3484 | 57 | 193 |
| Recorded location match | 359 | 2 | 3292 | 249 | 30 |
| Match with a literal | 23 | 12 | 2966 | 575 | 5 |

These are hypothetical ceilings only for these evidence sets. Even
the broad grant includes unrelated namesakes and covers 51 fewer
forced entries than the 244 required at fixed payments. Actual
1296/1024/262 did not move in rounds 411–420. End the binding screen.
Change the question to B at the 265 unsupplied parameters: how many
are unused, forwarded unchanged, transformed or used for dispatch?
Measure which checks could protect downstream uses without claiming
that unused arguments have a known type.

### 421 — Uses of parameters without a mapped explicit supply

Run unsupplied_uses.rb with the entry_dispatch arguments. For the
265/265/109 left by the broad explicit screen, classify same-name
local reads in the indexed definition, including defaults. No read
13/13/13 does not imply unused: bare super can forward an argument.
Nested reads 27/27/10 and competing writes among remaining reads
4/4/3 stay separate. The rest partition into direct argument, block,
association value or store syntax 80/80/34, non-conversion receiver
58/58/10, conversion 10/10/6, mixed 42/42/19 and other 31/31/14.
These are syntactic candidates, without a binding or type guarantee.

Intersect with GuardTable after elimination. Only 1/1/1 is a logical
guard candidate with a non-nil tag. Its support includes zero additional
open targets outside the 265. No installation, type assumption or
score change. Next trace the 80 forwarding candidates to destination
positions, testing for independent evidence at the receiving end.

### 422 — Independent evidence at forwarding destinations

Run forwarded_anchors.rb with the entry_dispatch arguments. Resolve
plain field stores and directly bound arguments (including keyword
values) at a unique lexical app definition with matching recorded
dispatch. Of 80 forwarding candidates, eight reach formal slots and
two field slots. Walk upstream from destinations with the source
blocked even through cycles. Eight have no independent tag and two
(2/2/0) have a non-nil tag. Other inputs to a join cannot establish
the forwarded argument's type. No guard or new score credit.

70/70/31 remain unmapped. Overlapping route counts are 40/40/18
without a unique lexical app definition, 13/13/8 lacking a lexical
receiver, 19/19/5 indirect and 1/1/0 unresolved lookup. Next screen
the 40 for recorded inherited or gem destinations. Absence of a
lexical definition alone does not establish external dispatch.

### 423 — Recorded destinations beyond lexical forwarding

Run forwarded_lookup.rb with the entry_dispatch arguments. For the
40/40/18 forwarding candidates without a unique lexical app body,
require agreement across recorded self hosts or use a spelled constant
receiver. Keep construction separate. Fifteen have lookup gaps, two
lack a chain, three lack the definition and two need constructor
evidence. No inherited application body matched.

Eighteen point to gem entries. Ten lack verified pinned bodies,
six have a body but no ordinary binding to this read and two (2/2/2)
bind by expression identity. Neither bound formal has a recognized
entry check. This does not exclude checks deeper in the implementation.
No added credit, assumptions or installed guards. End the forwarding
route after three flat rounds. Next test the 58 receiver-only inputs
for B by checking whether their observed selectors discriminate
between possible classes, retaining unknown dispatch explicitly.

### 424 — Selector intersections for receiver-only parameters

Run unsupplied_protocol.rb with the entry_dispatch arguments. Among
58/58/10 receiver-only parameters, 22/22/7 use several selector names.
Compare all syntactic uses to EagerLimits' restricted evaluation prefix.
Intersect recorded instance-side class masks only. Classify common
ancestors excluding Object, BasicObject and Kernel as in ProtocolGuards.

| Recorded result | All uses | Prefix |
| --- | ---: | ---: |
| No selector | 0 | 14 |
| No matching class | 2 | 0 |
| One class | 15 | 10 |
| Several with a shared class | 7 | 6 |
| Shared module only | 33 | 26 |
| No shared ancestor after exclusions | 1 | 2 |

Of the five lost singleton profiles, four lose all selectors and one
admits multiple classes. Conditional sends can spuriously narrow a
profile. None of the ten remaining singleton profiles is currently
untyped. The prefix is a syntax screen, not a proof of execution.
External input, method_missing, dynamic definitions and incomplete
lookup remain unknown in all 58. Zero finite sets, checks or waivers.
Defer the small singleton subset. Next measure how much recorded
ambiguity survives when calls with the right name but incompatible
argument lists are distinguished, without eliminating opaque bodies.

### 425 — Argument compatibility within recorded receiver masks

Run protocol_shapes.rb with the entry_dispatch arguments. Keep the
14 empty prefixes out of the class comparison. For the other 44,
check every prefix call against the first recorded definition and
require an exact application body or pinned gem body. Reject a
recorded class only on a supported arity or keyword mismatch.
Keep unverified bodies and unsupported layouts unresolved.

Of 29131 parameter-class pairs, 7705 accept the screened layouts,
21404 are unresolved and 22 have a mismatch. All 22 occur on five
targets that still have multiple candidates. Of the 34 ambiguous
targets, 30 include unresolved bodies or layouts and four have only
accepted candidates. Of ten recorded singletons, seven have accepted
layouts and three are unresolved. No new singleton. All 58 still
have unknown external or dynamic possibilities. No finite set,
waiver, guard or credit. Next compare the benefit of multi-selector
requirements across the full open parameter cohort, keeping individual
selectors separate from requirements on a single execution path.

### 426 — Incremental discrimination from selector intersections

Run selector_gain.rb with the entry_dispatch arguments. Screen all
818 open parameters, separating 22 with same-name local writes or
targets. For each nonempty intersection ask whether any individual
selector already yields that exact recorded class mask. An empty
intersection is not a successful narrowing.

| Outcome | All syntactic uses | Restricted prefix |
| --- | ---: | ---: |
| No depth-zero receiver selector | 433 | 531 |
| Empty mask | 2 | 0 |
| Singleton from one selector | 49 | 27 |
| Singleton requiring intersection | 7 | 3 |
| Narrower but still multiple | 43 | 15 |
| Multiple with no extra discrimination | 262 | 220 |
| Possible rewrite | 22 | 22 |

120/120/34 have multiple names across all uses, 40/40/2 in the
prefix. Joint-only singletons cover 7/7/1 and 3/3/0 respectively.
Syntactic calls can occur on mutually exclusive paths. Neither
screen proves execution or exhausts dynamic receivers. No newly
finite set, guard or credit. Three flat rounds end selector screens.
Next switch to B across all target kinds: measure the loss caused
by rejecting mixed nominal joins versus missing value evidence,
retaining each alternative and keeping checks outside the score.

### 427. Can broader unions rescue the unpaid B rows?

OpenGuardCauses.report(data,projects) freezes the 174 slot, 146 external,
73 review replay. Solve on the full graph before intersecting with the
2,453 open targets. Product labels enter only in the last audit column.

| B outcome | All | Excluding action returns | Product untyped |
|---|---:|---:|---:|
| Survives with non-nil evidence |120|117|47|
| Survives with only nil |162|151|46|
| Additional survivors with unlimited width |1|1|0|
| Tagged but still missing an upstream branch |24|24|8|
| Untagged with value links |165|157|85|
| Untagged without value links |1981|1892|795|

The last row comprises 1,010 returns, 717 parameters and 254 fields.
Of those, 1,475/1,406/593 have only opaque inputs, 403/390/163 only
free_result conversions, 42/42/15 only sources outside the table and
61/54/24 mixed categories. A receiver tag does not type its result.
With 208 open slots dispensable, at least 1,773 of these rows need a
new tag or incoming link for this B model to cover the gap, even granting
every other row. This bounds rows needing evidence, not distinct decisions
or guards. Even fixing all conversion-only rows leaves at least 1,370.
No installed guards or additional credit. Next isolate opaque inputs
that could share evidence through a common producer.

### 428. Exact expression overlap at opaque boundaries

OpaqueSites.report(data,roots,projects) compares Prism byte ranges
within each app. Use OriginSites for simple tails and sole field stores,
and Binding.match for same-name calls inside indexed definitions,
including defaults. Restrict sharing to rows with one indexed range.
The frozen 393 replay precedes selection and product audit follows it.

| Indexed expressions | All | Excluding action returns | Product untyped |
|---|---:|---:|---:|
| None |654|607|290|
| Multiple |152|152|68|
| One, unique among singleton rows |639|627|225|
| One, shared among parameters only |4|4|2|
| One, other sharing |26|16|8|

669 singleton rows occupy 654 ranges. Even granting all collisions
saves only 15 duplicate hypotheses in this screen. A final field
assignment can share its RHS with a return. Conversely, Shop and
Market can both define save(x) while only Shop receives save(1).
Name and shape cannot distinguish them. Unseen writes, dynamic calls
and repeated evaluations remain unresolved. No paid confirmation
removed, no B checks installed. Defer exact overlap below 40.
Unindexed rows split into returns 270/223/123, parameters 263/263/109
and fields 121/121/58. Next test whether explicit return paths and
branch tails can restore complete input sets for the 270 returns.

### 429. Return paths missing from the simple expression index

OpaqueExits.report(data,roots,projects) revisits the 270 unindexed
returns in the frozen opaque cohort. Collect explicit returns even in
discarded statements, implicit nil arms, case arms, rescue paths and
both short-circuit operands. Check the visited returns against the AST.
This is a syntactic overapproximation of normal exits. It does not
establish reachability, receiver identity or the result of a send.

| Nonliteral inputs or reason for exclusion | All | Excluding action returns | Product untyped |
|---|---:|---:|---:|
| Calls only |217|174|89|
| Local or field reads only |10|10|4|
| Both |3|3|3|
| Unsupported tail |20|18|16|
| Unvisited return |11|9|6|
| Control flow excluded |9|9|5|

230/187/96 have indexed exit shapes. Zero have only literal exits.
The 217 split into 177/137/58 with blocks on all call expressions
(including block arguments), 32/29/23 without and 8/8/8 mixed.
A return inside an iterator may bypass the apparent final expression.
Keep such rows unknown. No guard, waiver or score change. Close the
three-round opaque input screen. Next examine result contracts of
block-taking methods, distinguishing receiver, block and wrapper results.

### 430. Retrospective and core contracts for block calls

Rounds 421–430 left the 393-decision score at 1,296. Syntactic
receiver intersections could not exclude dynamic alternatives.
Unbounded unions rescued one B candidate and exact expression overlap
could remove at most 15 duplicate hypotheses. Shift from input grouping
to the actual definitions behind repeated calls with blocks.

BlockContracts.report(data,pairs,projects) uses each locked core RBS
before product audit. Pool block overloads by name across owners and
compare outer return shapes across all indexed result calls per row.

| Signature screen | All | Excluding action returns | Product untyped |
|---|---:|---:|---:|
| Missing at least one name |118|78|22|
| Alias or open overload uncertainty |32|32|18|
| Conflicting shapes |3|3|3|
| Self type |6|6|3|
| Same variable as block result |2|2|0|
| Nominal |7|7|6|
| Boolean |1|1|0|
| Other variable |2|2|1|
| Other |6|6|5|

An equal type variable does not prove identical values. A nominal
shape does not prove a wrapper or agreement on the class. Neither
dispatch nor argument compatibility follows from this index. No
contract assumed free, no waived checks or B credit. Of the missing
118, 92/53/18 use only implicit receivers or self. Across apps these
92 have 14 distinct sets of method names, largest 42 and top five 75.
Next check definition owners and source bodies for the largest group,
keeping overrides and unresolved receivers separate.

### 431. Recorded overrides and the downstream ceiling

BlockHosts.report(data,pairs,projects,tables) reuses the frozen paid
selection and test eager tables. Check every recorded host including
the lexical owner in its ancestry. Require agreement on the first
definition, original name and a matching locked gem body for a pinned
hit. Count extra targets by closing after hypothetical grants, excluding
the grants themselves. Apply product masks last.

| Hypothetical grant | Direct (all / non-action / untyped) | Additional |
|---|---|---|
| respond_to |42 / 3 / 4|2 / 1 / 0|
| Remaining implicit or self |50 / 50 / 14|4 / 4 / 1|
| Both |92 / 53 / 18|6 / 5 / 1|

All 42 agree within each table on ActionController::MimeResponds
with no recorded override. The remaining 50 split into gaps 25/25/3,
app lookups 13/13/5 and pinned gem bodies 12/12/6. Agreement cannot
exclude late definitions. As in rounds 354 and 398 the selected
callback may return a value or be absent, regardless of the registration
block's result. No uniform result or review waiver follows. Even perfect
coverage of these 92 yields at most 98/58/19 with fixed decisions.
Next measure which open producers are prerequisites for many further
targets across all families, counting joint prerequisites separately.

### 432. Individual inputs versus joint prerequisites

InputFanout.report(data,projects) replays 393 payments and uses the
round 379 input identity (one stopped edge, review or contract per app).
Relaxations preserve every other obligation. Nine cyclic or otherwise
unresolved rows stay outside the 2,444 potential gains.

| Missing inputs per target | All | Excluding action returns | Product untyped |
|---|---:|---:|---:|
| One |1390|1314|518|
| Two |566|551|226|
| Three |230|227|109|
| Four or more |258|242|122|

Of 3,738 inputs, 1,282 independently unlock one target and 54 unlock
two. The 1,390 split into entry 543, send 440, local 347, review 20
and contract 40. Supplying all 1,336 such inputs together adds only
14/14/5 beyond their individual gains. Of the rest, 166/164/94 need
both kinds and 874/842/358 rely exclusively on joint-only inputs.
At least 841 of the 2,245 needed gains require joint-only evidence.

For a lower bound, distribute one unit per input equally among all
targets needing it. For any subset, summed weights cannot exceed the
number of distinct inputs required by that subset. The 2,245 smallest
weights sum to at least 2,810 after rounding up. This is a lower bound
on distinct graph obligations under these relaxations, not a count of
decisions, runtime checks or distinct values. One rule can discharge
many obligations. No score change. Next measure which rules must cover
the joint-only inputs even after allowing all 199 omissions.

### 433. Joint-only obligations after allowing 199 omissions

JointInputFloor.report(data,projects) removes every input that could
unlock any target by itself at the fixed 393 payments. For each family
separately distribute each remaining input's unit weight across its
dependent targets, discard the 199 largest weights and round the sum
up. Each row gets its own omission budget. Bounds need not be jointly
attainable. Product status is used only for the last cohort count.

| Joint-only input | Targets all / excluding actions / untyped | Required targets | Inputs | Input lower bound |
|---|---|---:|---:|---:|
| All |1040 / 1006 / 452|841|2402|1484|
| Reviews |805 / 775 / 332|606|1461|742|
| Send stops |387 / 375 / 184|188|457|150|
| Contracts |343 / 331 / 113|144|175|15|
| Local |123 / 121 / 79|0|185|0|
| Entry |38 / 38 / 13|0|92|0|
| Other |37 / 28 / 16|0|32|0|

First steps account for 873 reviews affecting 802/772/329 targets
with a lower bound of 539 checks. Later steps account for 585 affecting
376/356/167 with a bound of 148. Three memo checks touch five targets.
851 reviews only serve rows without an outstanding contract, 605 only
serve rows with one, and five serve both. This classification includes
any outstanding contract on the row, even one that can unlock a separate
target alone.

Leaving joint-only reviews unresolved caps the score at
1,296 + 2,444 - 805 = 2,935 even if all other inputs are resolved.
These obligations can share proofs. No new waiver, decision or guard.
Next examine the 873 first steps for shared definition evidence
across otherwise distinct paths, keeping receiver identity explicit.

### 434. First-step reuse with receiver identity retained

Run FirstReviewReuse.report(data,runs,scans,tables,projects) with
CallShapes.collect_flow runs and test eager tables. Verify each review
token against its original path. Compare within apps only. The 873
joint-only initial reviews are occurrences, distinct from the original
898 locations. Affected cohorts overlap.

| Screen | Reviews | Affected all / excluding actions / untyped |
|---|---:|---|
| Unknown class with slot and simple positional arity |607|560 / 535 / 227|
| Other unknown |239|253 / 246 / 112|
| Opaque lookup |22|19 / 19 / 4|
| Recorded lookup |5|7 / 7 / 3|

The five class-set, definition, location and arity signatures are
distinct. Late mutation risk remains. For the 607, an optimistic
grouping by receiver slot, name and arity gives 410 groups including
330 singletons. The largest has 29 reviews. Repeated groups could
collapse at most 197 duplicates. Even granting this grouping, the
round 433 bound requires at least 166 groups, including at least 93
singletons. Without grouping the corresponding lower bound is 313
reviews. A slot can contain different classes on different executions.
No actual confirmation shared, no score change.

Close three flat prerequisite audits. Next switch to B and test what
a class check on the receiver itself can establish at these paths,
including subclass overrides that survive a nominal check.

### 435. Can the current guard table supply receiver classes?

GuardedDispatch.report takes the same inputs as FirstReviewReuse.
Intersect its 607 slot reviews with the solved B table. For each
candidate require original name and source line on every nominal base,
then agreement over recorded object and singleton chains containing
those bases. Include nil and both Boolean cases where applicable.
A Shop check accepts Market < Shop even if Market overrides sell.
Singleton methods and unknown definitions remain risks.

| B status or source without candidate | Reviews | Affected all / excluding actions / untyped |
|---|---:|---|
| Non-nil evidence present |10|13 / 13 / 0|
| Nil only |6|7 / 7 / 3|
| External contract |332|335 / 325 / 116|
| Parameter |85|84 / 84 / 40|
| Field |114|117 / 100 / 60|
| Return |60|61 / 60 / 32|

All 16 candidates already lack complete lookup evidence on their
bases. None reached the descendant comparison. Do not infer absence
of overrides. The other 591 touch 547/522/224 distinct targets.
External tokens are outside the B target table by construction.
At least 94 of these 332 external-root reviews need evidence under
the round 433 bound. No checks placed or waived. Defer the 16 and
next measure candidate generation for external results separately.

### 436. B proposals at memoized external readers

ExternalGuardCalls.report takes the same inputs as GuardedDispatch,
with ExternalGuardCalls.new(root,project,dir) readers replacing tables.
Screen the 332 external first steps. Require pinned reader bodies whose
memoization RHS ends in the expected constructor for params or errors.
Propose testing the returned object at each use, including cached values.
Compare recorded descendants, the downstream pinned definition and
argument shape. Product labels enter only after grouping.

| Outcome | Review occurrences | Affected all / excluding actions / untyped |
|---|---:|---|
| Parameters, existing binder |61|63 / 62 / 19|
| Parameters, positional rest extension |15|19 / 19 / 11|
| Errors, unresolved argument shape |46|32 / 32 / 1|
| No proposal |202|216 / 207 / 82|
| Reader lookup gap |8|6 / 6 / 4|

Targets can overlap. The two proposals cover 122 occurrences, with
76 conditional shape matches. The rest extension only handles simple
positional calls with required prefix and suffix counts satisfied.
A shape failure can mean unsupported syntax. The pinned params= setter
stores non-Hash values unchanged. A truthy String can therefore bypass
construction and fail a proposed Parameters check. No guarantee that
a check preserves behavior, no installed check, no waived review or
derived type. Next measure the remaining path obligations for the 76,
keeping hypothetical guard support separate from score credit.

### 437. What remains after the proposed Parameters checks?

GuardPathResidue.report reuses round 436 inputs. Keep app, target,
occurrence and step when matching later reviews. A reader contract
is a separate app-local hypothesis. Restrict counts to affected
targets and preserve the original 393 payments. Among 76 matched
paths, lengths one through four occur 27, 39, 8 and 2 times.
They touch 82/81/30 distinct targets. Of these 52/52/12 need a later
step and 59/58/22 need a reader contract. These sets overlap.

| Hypothetical obligations supplied | All | Excluding actions | Product untyped |
|---|---:|---:|---:|
| All matched first steps |4|4|2|
| All steps on those paths |17|17|6|
| First steps plus reader contracts |22|21|14|
| All steps plus reader contracts |70|69|26|

The four first-step gains require multiple matched inputs together.
The remaining twelve after the broadest grant include other reviews
(10), send stops (5), contracts (2) and local inputs (3), with overlap.
An occurrence check cannot establish a global reader contract or a
downstream result type. These are structural ceilings within this cohort.
No assumption, check or score added. Close three flat receiver-check
rounds. Next inspect the result side of the 70, separating explicit
return evidence from receiver-to-result edges without a known result.

### 438. Result evidence in the 70 structurally reachable rows

GuardPathResults.report takes the round 437 arguments. Trace all
value alternatives with the fixed payments and the remaining review
and contract tokens of the 70 hypothetically available. Neither
gate nor free_result dependencies propagate the receiver's type.
All 70 depend on a conversion, 66/65/25 directly and 4/4/1 indirectly.
Of these, 65/65/24 have no exact tag, 1/0/1 has only nil and 4/4/1
have a non-nil tag on another path. None of these tags proves the
conversion's result. No increment, waiver or installed check.

22/21/14 involve only one-step matched paths and 48/48/12 involve
longer chains. Group by final selector on matched paths, keeping
disagreement separate. The largest groups are permit (35) and []
(14). A selector alone gives no dispatch evidence. In the pinned
Strong Parameters implementation require can return false for a
single key or an array for multiple keys. A receiver check cannot
establish a uniform return. Defer individual groups below 40.
Next audit conversion result evidence across all 2,444 potential
gains, distinguishing missing outputs from explicit alternative tags.

### 439. Missing conversion results across all potential gains

ResultObligations.report(data,projects) walks upstream from each of
the 2,444 structurally reachable additions at fixed payments. Follow
value copies, ignore gates, and stop at paid nodes or the first result
conversion on each branch. Count each projected conversion edge once
per target even through a diamond. No receiver tags pass through it.
Tags here are explicit graph literals, excluding paid type choices.

| Conversion on value path | Alternative tags | All | Excluding actions | Product untyped |
|---|---|---:|---:|---:|
| Yes | None |478|461|200|
| Yes | Nil only |55|53|14|
| Yes | Other present |61|61|27|
| No | None |1661|1582|675|
| No | Nil only |123|114|37|
| No | Other present |66|63|22|

594/575/241 need conversion results, 557 directly and 37 through
copies. In 528 the only value boundaries encountered are conversions.
66 also reach paid or opaque inputs. Other paths do not establish
the missing results. Among 645 distinct edges, 595 support one target,
44 support two, five support three and one supports six. Even granting
all 1,850 other targets, at least 395 affected targets must be covered.
The round 433 fractional bound requires evidence for at least 360
distinct conversion edges. These are neither additional decisions
nor physical check counts. No guard, waiver or score change.
Next compare this requirement to recurring terminal operations and
separate plausible output checks from unknown results.

### 440. Retrospective and terminal operation ceilings

Rounds 431–440 left 1,296 unchanged. Even the 70 structural gains
from the broad Parameters grant all require conversion evidence.
Across all potential gains at least 395 targets need such evidence.
Shift the question from receiver agreement to whether result checks
are compatible with the implementations and all incoming alternatives.

TerminalProposals.report(data,runs,projects) matches the projected
source within its row. Accept a terminal name only when all matching
paths agree. Affected counts overlap. Complete means every conversion
on that target belongs to the row, ignoring other gaps and checks.

| Terminal screen | Edges | Affected all / excluding actions / untyped | Complete |
|---|---:|---|---|
| Boolean proposal |133|116 / 116 / 38|112 / 112 / 36|
| Six scalar conversion names from AuxiliaryGuards |0|0 / 0 / 0|0 / 0 / 0|
| Other mapped names |473|459 / 441 / 190|457 / 439 / 189|
| Missing or ambiguous |39|23 / 22 / 15|21 / 20 / 14|

Among 200 names only [] reaches 40 targets (41). The boolean proposal
covers question-mark names, comparisons and negation. Ruby permits
a predicate to return a truthy object. A strict check could reject it.
Even granting all proposals, 283 further targets require evidence
for at least 252 remaining conversion edges by the fractional bound.
No check placed, waiver or credit. Next split the 133 by operator
and inspect actual return paths for counterexamples to Boolean checks.

### 441. Non-Boolean exits among recorded implementations

PredicateWitnesses.report(data,runs,projects,readers) takes one reader
per app constructed from its eager table, fixed source root and gems
directory. Index both instance and singleton definitions by name.
Require matching file, line and definition name before inspecting a
body. This is a counterexample search across same-name definitions,
not a closed set of possible receivers. The syntax screen includes
unreachable branches. Product masks are applied after grouping.

| Family | Edges | Touched all / excluding actions / untyped | Edges with a possible nil exit |
|---|---:|---|---:|
| Comparisons |61|63 / 63 / 14|36|
| Negation |30|28 / 28 / 5|0|
| Question-mark names |42|37 / 37 / 23|1|

Of 133 edges, 123 have opaque entries, eight multiple recorded
locations, one no entry and one a single location. None establish
actual dispatch. For 37 edges touching 38/38/7 targets a same-name
implementation admits a syntactic nil exit. The other 96 remain
unknown. No complete Boolean evidence. ActiveRecord::Relation#==
has no else for unmatched arguments such as nil. The named route
collection's key? returns early with nil for a falsey argument.
Neither witness establishes an actual failing app call. No check,
waiver or score added. Next assess whole-target Boolean compatibility
including non-call alternatives rather than trusting the last name.

### 442. Direct source census, first pass

Run direct_kinds.rb with four tuples (fixed source, graph project,
eager snapshot directory, audit project). Reuse the round 233 forced
intersection, including paid slots. Exclude missing and initialize rows.
The four counts are 406, 644, 233 and 604. Capture provenance during
extraction before projection. Group by direct stopped inputs only.
Mixed classifications stay unknown. A source span is local to one
app's combined parse. Formal boundaries use the parameter slot.
Library contracts use package version, recorded owner, method and
block presence. Recorded lexical lookup is a provider hypothesis.
No closed-world premise or finite dispatch claim is used.

985 of 1,887 have both a source and a proposed route. Of these,
593 need new derivation (243 formal bindings, 16 argument bindings,
119 local reads, 72 containers, 63 field writes, 39 cached values,
23 control flow and 18 application methods), 271 have no visible caller and are entry check candidates,
and 121 are library contract candidates. Unseen callers do not prove
Rails entry. Unknowns include 368 unresolved receivers, 120 missing
methods, 98 unknown actuals, 92 expressions, 91 mixed, 69 opaque,
28 unavailable, 19 absent chains, 10 aliases and 7 other providers.
The separate product audit reports 755 typed, 260 interface, 97 void,
763 untyped and 12 absent. Absence is not evidence of a type.
No guards installed, contracts accepted or decisions changed.

### 443. Direct source coverage, second pass

Run direct_summary.rb with the four round 442 tuples. Split previously
unclassified expression stops by parser category. A join with different
kinds but a single derivation route is now a separate category. Mixed
routes stay unknown. No earlier known category was reassigned. These
changes add 84 places. The 1,069 classified rows split into 677 for
derivation, 271 for entry checks and 121 for shared contracts. The
remaining 818 have no assigned route. These are planning estimates.

Rank sources by distinct targets touched within each category and
break ties by serialized source ID. Count a place only when all its
direct stopped inputs are in the prefix. This is coverage of direct
stops, not complete proof of a type. Repeated use of a source within
one target counts once. Record product categories after ranking.
The 14 Rails keys cover 116 rows, including 112 for the first ten.
A shared method key may require several overloads and additional
receiver evidence. No type or dispatch assumption made free.

### 444. Direct source census and scenario

[Aggregate table, classification boundaries and scenario](direct_sources_444.md).
Use direct_summary.rb with the same four tuples as round 442. The full
source replay agrees with the cached extraction. Candidate application
locations are grouped only after all recorded same-name definitions
agree. Unknown receivers are retained for dispatch. No score change.

### 445. Definition keys versus return contracts

RailSourceAudit.report(raw,tables,projects) retains the round 444
ranking. The top ten recorded Rails keys touch 112/53/17 rows with
all stopped sources present. 73/25/13 are block calls whose indexed
hosts agree per call (respond_to 50, transaction 20, create 2, set 1).
Agreement does not establish block behavior or rule out late changes.

39/28/4 use new. The extractor records initialize for constructor
lookup. Its return value does not specify the result of new.
Looking up the class-side new instead yields 20/16/1 rows with
gem definitions and 19/12/3 unresolved. The other four Rails rows
contain one more unresolved constructor and three block calls.
Both recorded ActiveRecord::Inheritance::ClassMethods#new versions
can select a subclass from attributes, scope or defaults, then
delegate to subclass.new or super. Do not assume exact identity.

Thus 14 Rails keys in the census are candidate lookup groups only.
Three initialize groups cover 40 places. The remaining 11 block
groups cover 76. The number of sufficient contracts is unknown.
No waiver or type credit. Next measure whether information about
the consumer of a block result can eliminate the need for a
uniform callback return contract across those 76.

### 446. Consumers of Rails block call results

RailBlockUses.report(data,raw,tables,projects,roots) joins the round
444 cohort to the frozen 393-payment graph. Verify the complete forced
population before grouping. Ignore gates as value consumers. Of
76/28/14 targets, 8/8/3 have other slots taking their value directly
and 68/20/11 have no other recorded user. Among those 68, same-name
calls in the combined app parse may consume a value for 37/12/8,
appear only as discarded nonfinal statements for 5/5/1 and are
absent for 26/3/2. Name collisions, dynamic sends and framework entry
remain unresolved. No evidence here licenses void or a uniform type.

Three targets are already paid. Supplying all 76 stopped results
hypothetically while retaining other inputs and gates adds 73/25/12
direct and 4/2/0 downstream. Only four other places benefit even from
the full grant. No credit. Next evaluate how many of the 76 require
distinct callback results even under common framework contracts.

### 447. Callback obligations left by Rails contracts

RailCallbackRoles.report(raw,tables,projects,roots) joins the 76
block-call rows to the parsed app corpus by span and selector.
Each category has as many distinct outer call spans as targets.
These are conditional roles, without a claim of exhaustive dispatch.

| Role | All | Excluding actions | Product untyped |
|---|---:|---:|---:|
| Selected response may supply result |46|3|5|
| Block result may flow through wrapper |19|19|7|
| Bare format registrations only |4|0|0|
| Explicit control markers |3|2|2|
| Record creation or lookup |3|3|0|
| Batch iteration |1|1|0|

A common wrapper rule still leaves 65/22/12 sites with potentially
site-specific response or block results. A selected response can be
absent. Both locked transaction implementations rescue Rollback,
so even a known normal block result does not cover every exit.
Creation can return a record even when the block returns a Boolean.
The remaining 11 are not established as safe uniform results.
No score change in rounds 445–447. Close the Rails family and move
to the 271 unseen formals. Next separate entry boundaries with
independent type evidence from checks requiring a new hypothesis.

### 448. Independent evidence at unseen formals

UnseenEvidence.report(data,projects,roots) selects the 271 direct
no_visible_call rows before product audit. EntryChecks finds no
first-statement rejecting class guard. Six contain another class
test, which can be branch-local. Bind same-name calls across the
combined parse, including new for instance initializers. This
deliberately includes unrelated receivers. A name match alone does
not establish that an argument reaches the formal.

| Candidate argument evidence | All and excluding action returns | Product untyped |
|---|---:|---:|
| No name |104|34|
| No binding |20|11|
| Bound, no recognized literal |124|46|
| Only nil among known literals |2|2|
| Multiple literal classes |6|1|
| One non-nil class with unresolved calls |13|9|
| Uniform non-nil literal across all named calls |2|1|

At fixed payments 36/36/15 are paid. Even granting the entire
cohort hypothetically adds 235/235/89 directly and 17/17/8 beyond.
No entrance guard installed, no dispatch waiver or type credit.
Next measure the 124 without literals for independently anchored
actuals, retaining every ambiguous destination and each unknown.

### 449. Independent sources behind the 124 nonliteral supplies

UnseenOrigins.report takes the round 448 arguments. Keep every
compatible name match. Inspect literals in branches, prior single
top-level literal assignments, constant constructors and lexical
methods or fields with one base tag and no opaque or conversion
dependency. Exclude nested scope bindings and nonunique caller
definitions. Constructor identity and base premises would still
require checks. No candidate in these categories was found.

| Compatible actuals | All and excluding actions | Product untyped |
|---|---:|---:|
| Unresolved send |33|14|
| Local read |27|11|
| Outside indexed context |26|9|
| Field read |8|1|
| Other |7|1|
| Mixed |23|10|

No compatible call in the indexed contexts also had a lexical
destination matching the formal. 26/26/14 targets had an additional
unbound same-name call. No closed-world claim or score change.
Defer individual groups below 40. Next examine the 104 without
named calls for entry evidence outside ordinary method bodies.

### Total string cases (461)

Run `ruby case_strings.rb` with four triples of source root, graph project
and product audit project, in the fixed order. The only new normal results
are literal strings on every arm of a case with an explicit else. Missing
arms can return nil. A return before the final string can bypass it.
Keep the original body identity and lexical self requirements.
No predicate result, dispatch waiver or product label is needed to choose
a branch. The saved graph replay at 393 decisions moves 343 + 953 to
346 + 954 (1,028 excluding action returns, 262 currently untyped).
The new plan uses 173 slot decisions, 146 external and 74 reviews.

### Nominal seeds (477)

Run `ruby nominal_seeds.rb` with four groups of source root, graph project,
product audit project, isolated boot directory and fixed bundle directory.
The definition-freeze premise costs one decision per app. The paired replay
at 393 decisions is 1,300 without it and 1,296 with four decisions reserved
before adding seeds. Three additional normal results depend on the frozen
definition table (349 + 950, excluding actions 1,027, currently untyped 260).
All three agreed with the product after scoring. No review was waived here.
A constant seed represents a class object, not an instance. A native new
must resolve first to Class. The late-name scan is lexical and conservative
about scope and timing; computed names and eval sites are counted separately.
Keep unavailable values unknown. Only isolated single-expression method
results enter this first replay. Existing paid slots retain their dependencies.

### Application calls (478)

Run `ruby nominal_calls.rb` with the same groups as nominal_seeds.rb.
Resolve direct nominal calls through the frozen chain and require matching
original name, application path, definition line and argument shape.
Keep the existing all-calls premise for parameter transfer. Require all
same-name sends in the index to bind to the same definition and the
values to agree. This does not prove coverage of dynamic callers.
The four-app replay found 49 return links already present and 184
candidate formal slots, with no newly scored slots. A remains at 1,299.

### Fixed core contracts (479)

Run nominal_contracts.rb with the same inputs as nominal_calls.rb.
Read core declarations from the exact Gemfile.lock RBS versions (4.0.3
and 4.2.0) using the installed parser. Only native entries with matching
owners are admitted. Signature identity is owner, side, name and resolved
method type, independent of the app. This pass excludes blocks, keyword
arguments, argument expansion and untyped overloads. It filters by arity
and disjoint literal classes, retaining the union of ambiguous returns.
Multi-type outputs remain pending outside the single-type score.
One shared signature supports one new String result, matching the audit.
An arithmetic chain has a wider numeric union than the product Float:
the arguments include sends whose dispatch this pass cannot establish.
Neither a narrower guarantee nor a product error follows from that union.
At 393 decisions the A column moves from 1,299 to 1,300 (350 + 950).

### Method bodies (480)

Use nominal_body.rb with the five inputs per app listed for nominal_seeds.rb.
Join explicit returns with the fall-through result. Missing case and if
arms contribute nil. Unknown arms invalidate the join. Only a dominating
top-level single local write can be substituted. Reject blocks, binding
and nested definitions. A memo expression requires one visible store,
no indexed writer and no detected reflective store on its defining owner.
It describes the normal result after the expression, never the value
before initialization. This is conditional on field identity and the
existing all-stores premise; the frozen definition table alone cannot
guarantee the absence of external writes.

The saved four-app graph adds five conditional memo results (four typed
matches and one untyped). One optional String case agrees with the product
but stays outside the exact single-type score. At 393 decisions, A reaches
355 + 950, with 1,033 excluding action results and 261 currently untyped.

### Fixed point (481)

Use nominal_closure.rb with the same inputs as nominal_body.rb. Each round
reads a snapshot of complete results, including unions. No arm may be
unknown. A result is inserted only after all its dependencies are ready.
A recursive component with no ground result remains unknown. Never use a
free-result path as a type witness. Paid slots without supplied nominal
types remain structural inputs only. Application binding runs before
iteration; only the supported return expressions are revisited.

| Replay at 393 | Base | Followers | Total | Without action returns | Currently untyped |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original | 346 | 954 | 1300 | 1028 | 262 |
| Four reservations only | 346 | 950 | 1296 | 1024 | 260 |
| Frozen definitions and closure | 361 | 950 | 1311 | 1039 | 263 |

This adds 15 conditional base results, including seven supported by four
core signatures. Fourteen match typed product results and one is untyped.
Of 12 unscored unions, six differ in precision. Four use false where the
product uses bool. The symbol case loses literal precision and numeric
overloads lose argument precision. These are not demonstrated type errors.
Of 2,439 unresolved indexed slots, 719 wait on dependencies and the
largest direct stop is complex_call (265). The structural score does not
supply concrete types for all selected decisions.

### Terminal blocks (482)

Run nominal_blocks.rb with the same input groups. An inline terminal
block can use a native RBS contract only when the block overload has
a representable result independent of block type variables. Reject
nonlocal control transfers, variable writes, nested blocks and forwarded
callbacks. Literal containers identify the receiver only, never its
element types. Replay remains 361 + 950. Of 265 unresolved complex
calls, 170 have a terminal inline block, including 96 implicit receivers.

### Application block exits (483)

The nominal_blocks.rb replay now checks application method identity and
argument shape as well. A discarded yield is compatible with a literal
fall-through result only when all explicit exits also have independent
literal results. A forwarded result, unknown arm or nonlocal transfer
prevents this proof. Of 21 caller slots reaching the non-native block
check, 16 lacked a matching indexed definition and five failed the
independent-exit check. No added results at 393 decisions.

### Safe calls and assignment results (484)

Run nominal_shortcuts.rb with the same inputs. Safe navigation skips
dispatch and RHS evaluation only for nil. A normal writer expression
returns its RHS regardless of the setter implementation. Unknown receiver
types for safe sends and unknown RHS values remain unresolved. Two new
unscored results retain the individual true or false literal plus nil
where the product reports bool plus nil. The 393-decision replay remains
361 + 950. Across 61 attempted method results the last observed barrier
was an unknown RHS for 36 and a missing receiver type for 23.

### Revisit arguments in each round (485)

Use nominal_arguments.rb with the same inputs. For no-visible-call
formals other than constructors, repeat receiver lookup, argument matching
and actual evaluation against each snapshot. All indexed same-name calls
must resolve to the same definition before publishing a union. Retain
the all-calls premise, reject unsupported contexts and do not infer
coverage of dynamic entry points. The 393-decision replay is unchanged.
Of 235 unpaid unresolved formals, first barriers were absent matching
names (92), unknown receivers (65), unsupported contexts (49), argument
shape (16), lookup (5), unknown values (4) and outside this pass (4).

### Sibling blocks (486)

Index calls outside blocks and lambdas even when the same method has
other closures. Still scan nested writes and reflection. Calls inside
closures remain in the same-name coverage check with unknown context.
Unsupported contexts fell from 49 to 34. The 15 newly examined formals
stopped at receiver evaluation (8), argument shape (6), or lookup (1).
The 393-decision totals did not change.

### Blocks and safe sends at argument sites (487)

Match ordinary arguments independently of the block channel. Exclude
nil receivers only on safe calls, and require at least one dispatch
before publishing any type. A false receiver still needs lookup. Among
235 unresolved unpaid formals, shape barriers dropped from 22 to 20;
the other two now need receiver types. The paired scores did not move.

### Actual and default arguments (488)

The nominal_arguments.rb iteration also covers parameter-shape stops.
Evaluate omitted defaults in the callee and explicit arguments in the
caller. A default alone, with no indexed call, is insufficient. Unknown
arms prevent publication. Among 217 unresolved unpaid slots, first stops
were absent names (87), shape (37), receiver (32), context (31),
constructors (16), lookup (7), actual value (4) and other (3).
No new typed results at 393 decisions.

### 489 — Fixed slots around rest arguments

Only the nominal pass opts into extended binding. Reserve trailing required
slots from the right before assigning optional arguments. Extra literal
keywords can flow past named slots into keyword rest. Neither rest container
is inferred. Splat, forwarding, duplicate names and ambiguous hash conversion
remain barriers. On four apps the 217 shape stops now split into absent 87,
shape 35, receiver 33, context 31, constructor 16, lookup 7, actual 5 and
other 3. Neither newly matched slot yielded a type. At 393 decisions the
original and fixed-definition totals remain 1300/1028/262 and 1311/1039/263
(all, excluding action returns, currently untyped). No new product comparisons.

### 490 — Constructor arguments

Under the existing all-calls premise, join explicit class constructions
only when native Class#new and the exact indexed initialize body both
resolve. Reject subclasses, explicit initialize calls and any unresolved
new receiver in the application. This deliberately broad veto blocked all
16 remaining constructor slots in the shape cohort. No new comparisons.
Original 1300/1028/262 and fixed 1311/1039/263 remain unchanged at 393.

Retrospective: changing parameter binding alone over rounds 488–490
removed two shape barriers but resolved no slots. Next work shifts to
receiver provenance and proving disjoint targets before joining calls.
Unknown receivers still prevent inference when overlap cannot be excluded.

### 491 — Distinct same-name dispatch

Resolve receivers before binding. Skip a route only on successful lookup
with a different owner and the target absent from the receiver chain
(super could otherwise reach it). Unknown routes veto the join. Mixed
unions retain the actual if any route reaches the indexed body.
Four apps yielded 12 distinct (call offset, candidate definition) pairs
with a disjoint route across iterations. No additional parameter resolved.
Checking lookup earlier reclassifies first failures, so the change from
35 to 9 shape stops does not measure success. At 393 decisions original
1300/1028/262 and fixed 1311/1039/263 remain unchanged. No new comparisons.

### 492 — Class receivers through local aliases and implicit self

Follow single dominating local assignments to class constants, joining
complete if branches only. Keep singleton objects internal to lookup.
For a class receiver, native Class#new returns the instance type under
fixed definitions and the existing self/body identity premise. Delayed
named overrides block the lookup. No RBS contract is needed for this edge.

Four apps at 393 decisions: original 346+954=1300/1028/262, fixed
375+950=1325/1053/263 (all, excluding action returns, currently untyped).
All 14 additional slots came from implicit new on class self, zero from
local aliases. All 14 matched product types after inference. Unconditional
gain zero. RBS remains four signatures supporting seven slots. The fixed
budget includes 4 app premises, 146 external, 173 slots and 70 reviews.

### 493 — Implicit factory receivers for initializer arguments

Use the indexed caller's class self for bare new and self.new in a class
method. Keep instance methods, missing scope, and calls under blocks
unresolved. Forward arguments only after the native new and initializer
body checks. Among 346 syntactic new calls, 150 had a class via constants
or aliases and 17 more via class self. Another 179 remain unresolved.
All 16 initializer shape slots still hit the app-wide unknown receiver
veto. No additional comparisons. At 393 decisions original 1300/1028/262
and fixed 1325/1053/263 are unchanged.

### 494 — Constant lookup in lexical nesting and class ancestors

For a shadowed head, index lexical class/module bodies from the syntax
tree. Check lexical nesting before the class ancestor chain through Object.
The first recorded non-class/module or delayed binding blocks fallback.
Skip ambiguous nested qualified headers and singleton class scopes.

Paired four-app replay with scoped lookup off/on: fixed 375+950 to
385+950 (1325/1053/263 to 1335/1063/264). Original 1300/1028/262.
The 10 additional base answers all matched existing product types.
No unconditional gain. Three followers entered and three left, accounting
for the net one extra currently untyped slot. Budget: 4 fixed premises,
146 external, 172 slot, 71 review. Direct RBS use rose from 4 signatures
at 7 slots to 6 at 12. Of 346 new receivers, 224 resolved versus 167.

### 495 — Explicit module constants as receivers

Use a named module's singleton chain for an explicit constant receiver.
Keep module self unknown and do not seed module constants as classes for
construction. This uses definition metadata only, not observed values.
On four apps at 393 decisions, paired fixed replay moved from
385+950 to 386+950 (1335/1063/264 to 1336/1064/264). The only new
answer was Float and matched the product after inference. It requires
fixed definitions and a shared contract. Direct RBS use rose from six
signatures at twelve slots to seven at thirteen. No unconditional gain.
Original counts remain 1300/1028/262.

### 496 — Literal constants in the innermost lexical owner

Use the source literal of an immediate constant assignment, restricted
to unqualified reads in its owning scope and ordinary, non-delayed
bindings in the fixed table. The table supplies no observed value.
Require one write by short name across the indexed app. Reject competing
path writes, reflective stores or removals, autoload and names visible in
eval arguments. Computed eval remains a leak under fixed definitions.
An unresolved reflective store name disables this pass for the app.

74 bindings qualified across four apps. Paired replay at 393 decisions
moved fixed 386+950 to 388+950 (1336/1064/264 to 1338/1066/264).
Both additional String answers matched after inference. Both rely on
fixed definitions and body identity. No unconditional gain or follower
change. Original 1300/1028/262 and seven RBS signatures at thirteen
slots are unchanged.

### 497 — Literal-rooted initializer calls

For unique ordinary constant writes, follow literal-rooted call chains
through the final native definition table and fixed RBS. Keep the result
separate from seeds and charged contracts. Initialization can occur before
the definition snapshot. A method overridden during loading and restored
before the snapshot could return a different type. A does not cover that
interval. Of 60 syntactic chains, one yielded a singleton result under
the final table and none qualified for scoring. Four-app replay at 393
remains original 1300/1028/262 and fixed 1338/1066/264. No new product
comparisons or scored signatures.

### 498 — Receiver substitution for RBS self

Pass the concrete receiver separately from the method owner in native
contract lookup and fixed-point dispatch. Substitute top-level self
return arms after optional expansion. Preserve the declared signature
for cross-app deduplication. Missing receivers and unsupported result
types still fail the exact-type gate.

Paired four-app replay at 393 decisions moved fixed 388+950 to 389+950
(1338/1066/264 to 1339/1067/264). The new String result matched the
product after inference. It depends on fixed definitions and a shared
contract. No unconditional or follower change. Direct RBS usage rose
from seven signatures at thirteen slots to eight at fourteen. Original
1300/1028/262 remains unchanged.

### 499 — Container classes for intermediate dispatch

Use Array and Hash as receiver classes through dominating local writes
and intermediate native RBS calls. Discard generic arguments only on
the receiver path. Reject signatures containing untyped and never score
an erased container or an unresolved element type. Tests cover size,
element reads, reassignment, and generic intermediate results.

At 393 decisions paired four-app replay moved fixed 389+950 to 391+950
(1339/1067/264 to 1341/1069/264). Both new String answers matched after
inference. Both depend on fixed definitions and shared contracts. No
unconditional or follower gain. RBS usage rose from eight signatures at
fourteen slots to ten at sixteen. Original 1300/1028/262 is unchanged.

### 500 — Container receivers across application calls

Summarize unique indexed bodies when every explicit return and the tail
expression directly return array or hash literals. Reject unsupported
control flow and block scopes. Use the summary only for a receiver after
checking dispatch, source identity and binding. All arms must resolve.
23 methods qualified. Paired four-app replay produced no new exact answer,
no change to followers and no new product comparison.

Rounds 491–500: at 393 decisions original stays 1300/1028/262. Fixed
went from 361+950 to 391+950 (1311/1039/263 to 1341/1069/264).
The entire net gain was in the base. Only one more currently untyped
slot was covered. Most of the gain came from implicit construction (14)
and lexical constant lookup (10). The remaining gap is 2200. Next test
whether receiver evidence can discharge existing paid call reviews, using
exact definition matches and retaining reviews with missing premises.
The current fixed replay still spends 71 decisions on reviews.

### 501 — Replace direct return reviews with application dependencies

A paid receiver edge models result availability. Removing its review
alone would treat a receiver as the returned value. For one direct
return with one review, match the indexed body and argument shape and
replace both the gate and placeholder with a callee return dependency.
Late definitions keep the original review. Unknown callee returns still
require a source.

No replacement on the four apps. At 393 decisions original 1300/1028/262
and fixed 1341/1069/264 remain unchanged. No new comparisons. The 71 paid
reviews split into returns 35, fields 19, parameters 15 and memo 2.
Of the 35, five have nominal facts at the root (four method, one field).
Sixteen start from external slots without a nominal fact. A paid slot
alone does not supply a concrete receiver to the definition table.

### 502 — Recheck known roots against the application index

For a single reviewed return, match the receiver to its field or verified
method root, require one known type and verify the outer application
definition and binding. Retain field and root premises. The lookup
diagnostic alone cannot discharge a review.

Of 35 selected return reviews, 34 are first hops and one a subsequent
hop. 29 first hops lack receiver facts. All five remaining lookups point
into app code. Three have a single call body, one returns a local, and
one has several exits. None passed the full route check. Paired replay
at 393 decisions stayed original 1300/1028/262 and fixed 1341/1069/264,
with 71 reviews. No new comparisons.

### 503 — Common application argument checks

Share the extended positional and keyword matcher across indexed calls,
return propagation, block-independent results and reviewed calls. Preserve
separate block and safe-navigation checks. Rest containers are not typed.

Of five typed first-hop roots, two require multiple statements. The three
single calls all passed outer location and argument checks, but none of
their receiver-producing calls resolved to an indexed body. A fact on the
graph root alone cannot prove that a call reaches it. Across 501–503 no
review was removed. Leave review replacement and address receiver sources,
starting with generated field readers. Four apps at 393 decisions remain
1300/1028/262 without A and 1341/1069/264 with A. No new comparisons.

### 504 — Generated attribute readers

Match direct single-line attr_reader and attr_accessor declarations with
literal symbol names to the loaded reader owner, path, line and original
name. Require native Module macro lookup, no named late override and an
argument-free call on the declaring class's instances. Read field facts
under after-initialization, all-stores and field-identity premises. Reject
direct reads in initialize. The final table cannot rule out temporary
macro replacement during boot. Treat standard macro expansion at the
declaration site as conditional evidence.

63 reader locations matched across the four apps. Only five fields had
nominal facts. No new answers or product comparisons. At 393 decisions
original 1300/1028/262 and fixed 1341/1069/264 are unchanged.

### 505 — Symbolic reader dependencies before field decisions

Record reader-to-field dependencies without inventing a type. The trial
adds a producer to an outside contract when both endpoints exist. A field
decision remains a prerequisite and the external token remains selectable.
Both this trial and concrete reader expansion require standard_reader_at_load.
Keep that premise outside the official fixed-definition replay because the
final table alone cannot attest to macro dispatch during loading.

Of 63 recorded pairs, five had both endpoints, 37 only the field, three
only the contract and 18 neither. At 393 decisions both fixed and trial
yielded 391+950 (1341/1069/264). Trial changed external/slot/review from
146/172/71 to 148/170/71 with no net gain. Original 1300/1028/262 remains
unchanged. No new product comparisons. Defer this narrow contract route.

### 506 — Shared external results from fixed core RBS

For an external contract shared across arities, require the frozen lookup
to match the precise owner and side, a native implementation, and one
exact return shared by all declared overloads. Reject untyped signatures,
receiver-dependent results and Ruby overrides. Preserve dispatch premises
on consuming edges. The input projection already tends to select methods
with Ruby source locations.

Across four apps none of the 367 external tokens qualified. The 146 paid
tokens split into gem paths 113, application paths 17, other paths 5,
and missing or mismatched lookup 11. No new product comparisons. Original
1300/1028/262 and fixed 1341/1069/264 at 393 decisions remain unchanged.
The next source of contracts to test is RBS shipped by the pinned gems.

### 507 — Gem-bundled external contracts

Match the frozen method path against a lockfile-pinned gem directory and
its lib source. Load that gem's sig directory with the pinned core. Require
all signature locations in that directory and an invariant exact result.
Reject other versions, aliases, inherited core signatures and missing files.

Two of 294 gem tokens matched, including one of 113 previously paid.
At 393 decisions fixed moved from 391+950 to 394+949 (1341/1069/264 to
1343/1071/266). External 145, slot 172, review 72, fixed 4. Original
1300/1028/262 unchanged. No unconditional gain. The two new signatures
support three base locations, bringing usage to 12 signatures (14 prior
direct locations plus two external tokens). Following the literal leaves
of the three new base equations yielded one String and two String | nil,
all matching post-inference product labels. The single-type graph evaluator
only materializes the first. The other two are structural counts under
the existing metric. Two currently untyped followers entered and three
followers left. The remaining 112 paid gem tokens had 78 missing sig
directories/files and 34 unverified paths including 32 Bundler paths.

### 508 — Literal exits in pinned gem sources

For verified gem paths without bundled signatures, parse the source
without running it. Match a unique def by line and original name. Merge
explicit returns with the tail, including implicit nil for missing arms.
Require a single literal type or a boolean pair. Reject unknown exits,
nested bodies, yield, reflection and unsupported control flow.

Of 178 candidates, 103 lacked a matching def, 27 failed control checks
and 48 had other exits. The corresponding 78 paid contracts split
28/20/30. No substitution or new product comparison. At 393 decisions
original remains 1300/1028/262 and fixed 1343/1071/266. Next distinguish
generated definitions by their source sites before following their exits.

### 509 — Generated gem bodies

Index define_method and define_singleton_method blocks by their opening
line. Require a unique block and a literal name matching the original
method. Reuse the literal exit and control checks. Computed names remain
unknown. Of 103 unmatched definitions, 44 pointed to other block sites,
18 to computed names, one to an attribute declaration and 40 had no
identified body. The 28 paid cases split into 16 other block sites and
12 unidentified. No new answers, signatures or product comparisons.
Four-app replay at 393 decisions stays original 1300/1028/262 and fixed
1343/1071/266.

### 510 — Forwarded gem blocks and retrospective

Follow a literal-named method definition to its inline proc or lambda,
or one passed from a preceding single local assignment in the same
statement list. Match the original name and block line. Reject ambiguous
bodies, rebinding, reflective local access and computed names. Four-app
replay left the 44 other block sites unresolved. No new product comparison.

Rounds 501–510: at 393 decisions original stayed 1300/1028/262. Fixed
moved from 391+950 to 394+949 (1341/1069/264 to 1343/1071/266). Only
bundled gem RBS changed the total. The three source-body experiments
added zero. Leave that route. The gap remains 2198. Among unresolved
projected targets after decisions, 714 have dependencies without local
stops, followed by complex calls 265 and absent callers 235. Next trace
shared missing producers behind those 714 and implement propagation
from common inputs. Keep review requirements separate from value edges.

### 511 — Join value inputs independently of review gates

Propagate unions through complete return, pass and write rows. Retain
premises and signatures. Exclude gates, receiver availability, missing
inputs and dynamic messages. Keep unions internal under the existing
single-type scoring rule. Of 21 joined slots, 12 matched, one was
untyped and eight differed in precision. Seven had only one boolean
literal among the exits (or forwarded that result), versus product bool.
One joined four symbol literals and nil as Symbol | nil, losing precision
relative to the product. Neither direction showed an incompatible type.

Trace unresolved inputs to first forced nodes after the 393 decisions,
deduplicating by app and node within each target. Of 714 targets without
a local stop, 125 reached only reviews, 297 reviews and external contracts,
147 reviews and slots, 10 all three, 85 only slots, 49 only external
contracts and one no forced leaf. Of 194 external leaves, 67 recur and
one reaches 24 targets. This is overlap, not a gain estimate. No change
to original 1300/1028/262 or fixed 1343/1071/266.

### 512 — Shared external types at receiver sites

Reuse a verified invariant external result in fixed-point dispatch after
matching owner, side, original message and the frozen lookup at each site.
Carry the original signature and prerequisites. An outside contract with
no concrete result cannot supply a type even when selected by the budget.

Across the full four-app graph, 136 external contracts have more than one
direct dependent. 80 are selected but lack concrete types, 56 are unpaid
and unknown, zero have verified facts. This differs from the 67 recurring
unpaid leaves traced transitively from the 714 unresolved targets in 511.
No new dispatch used a verified shared result. At 393 decisions original
1300/1028/262 and fixed 1343/1071/266 remain unchanged. No new comparisons.

### 513 — Consistent class hypotheses for paid roots

PaidReceivers propagates paid origin identity across pure copies. For
each root, try the same recorded class across all selected first-hop
reviews. Skip aliases, named late definitions and dynamic sends. This is
a sensitivity experiment only. A matching class does not prove a receiver
type, a compatible call shape or a result. Unknown remains possible even
when just one recorded class matches. No product labels enter this pass.

51 of 72 reviews traced to 26 paid roots. 20 roots (41 reviews) had
multiple matching classes, five (seven reviews) had one recorded match
and one (three reviews) had none. For the external subset, 13 of 14 roots
had a match covering 35 of 38 reviews. No actual review was waived.
Original 1300/1028/262 and fixed 1343/1071/266 at 393 decisions remain
unchanged. Rounds 511–513 did not move the score. Leave the common-input
experiment and address the 265 complex calls by preserving argument shape
when contents of a splatted literal are statically available.

### 514 — Literal splat expansion

Expand explicit array splats and symbol-keyed hash splats at nominal
argument and contract checks. Reject nested dynamic spreads, duplicate
keywords and unresolved forwarding. The fixed apps contain no eligible
calls. This rules out the proposed explanation for complex-call stops.
At 393 decisions original 1300/1028/262 and fixed 1343/1071/266 are
unchanged. No additional comparisons.

Of 265 unresolved complex-call slots, 249 were method results. By syntax
present anywhere in the body, 192 contained blocks alone among the three
features, 23 blocks and writes, 11 blocks and safe navigation and 23
safe navigation alone. The rest were 12 fields and four parameters.
The 226 block-containing bodies are candidates, not confirmed causes.
Defer splats and test propagation from block exits to call results.

### 515 — direct yield results (trial only)

Join literal block exits at direct yield exits of indexed application methods,
including explicit returns. Nonlocal exits and unknown arms veto the trial.
Official inference continues to reject block-dependent results. Across four
fixed inputs neither run reached a direct yield exit (19 unindexed callers,
6 dependent). Both retained 394 + 949, 1071 excluding actions, 266 currently
untyped, 12 shared signatures and no new product comparisons. Legacy 1300.

### 516 — discarded calls before the result

Permit literal blocks on preceding standalone calls. Reject variable
writes, nonlocal returns and yield in those blocks, retaining the existing
body guards and checking all exits. Shop covers discarded values, early
returns and reassignment. Fixed four, legacy 1300/1028/262 unchanged.
With A, 395 + 949 = 1344/1072/266, one new assumption-dependent base,
no displaced results, 4 + 145 external + 172 slots + 72 checks, 12 signatures.
One new textual disagreement: the final expression is self. The product
preserves self, the class seed gives its enclosing nominal class. Both are
valid for an instance method; the former is more precise for subclasses.
No new unconditional results or additional RBS use.

### 517 — blocks in branch predicates

Allow a guarded block call as the direct predicate of if, unless or case.
Join every normal arm including missing else as nil. Reject block returns
and variable writes as for discarded statements. Shop exercises all three
branches and both exclusions. Four fixed inputs retained exactly the same
base and follower sets (395 + 949, 1072 excluding actions, 266 currently
untyped), 12 signatures and no changed concrete results. Legacy 1300.

### 518 — discarded values within conditional arms

Propagate result use through statements, if, unless and case arms. A final
call in an arm is discarded only when its enclosing conditional is itself
discarded. Shop checks a consumed tail, nonlocal return and captured write
as exclusions. On four fixed inputs the base and follower sets stayed
identical (395 + 949, 1072 excluding actions, 266 currently untyped).
No concrete type changes or new contracts (12 signatures). Legacy 1300.

### 519 — distinguish block-local and captured writes

Use Prism lexical depth to permit depth-zero local writes in guarded
blocks. Reject captured writes including multiple assignment targets,
and writes to fields. Shop covers explicit shadowing and block parameters.
Across four inputs the same 395 base and 949 followers remain, including
1072 outside action returns and 266 currently untyped. No changed concrete
types or new contracts (12 signatures). Legacy 1300. Three flat rounds
after the one discarded-call gain: relaxing these guards supplies no new
typed exits. Leave blocks and address parameter shape (217 stops).

### 520 — fixed arguments outside a dynamic positional expansion

For calls with positional rest, require enough explicit arguments on both
sides to bind every leading, optional and trailing slot even for an empty
expansion. Remove only the region absorbed by rest and reuse the ordinary
keyword and arity checks. Never type the expansion itself. Shop includes
multiple expansions, missing boundary slots and keyword separation.
Four inputs retain 395 + 949, 1072 excluding actions, 266 currently
untyped, 12 contracts and identical concrete results. Legacy 1300.

Rounds 511–520 gained one base via discarded calls and no followers.
Of 217 remaining parameter-shape stops, the nominal pass actually stopped
at absent candidate lists 87, receiver 55, context 32, dynamic construction
16, lookup 10, shape 9, argument 5 and other 3. These are first blockers,
not independent gains. Shift to recovering missing call sites.

### 521 — literal indirect calls

Index literal string and symbol messages sent via send, public_send or
`__send__`, retaining the original sites. Require native dispatcher lookup
and the ordinary destination and argument checks. Computed names supply
no evidence. Shop checks positional and keyword calls, late replacement,
unknown names and a conflicting unknown argument. Four inputs added one
candidate call and recovered none of the 87 absent parameter sites.
The 395 base and 949 followers stayed identical (1072 excluding actions,
266 currently untyped), with 12 contracts and no changed concrete types.
Legacy 1300.

### 522 — explicit instance super arguments

Search the frozen chain after the defining class for ordinary instance
methods, excluding constructors. Verify the child body and require the
parent location to match before binding. Indexed implicit forwarding and
nested block sites lack an eligible context. Shop covers literal flow,
late definitions, mixed forwarding and an unknown argument. Seven explicit
sites had eligible caller contexts across four inputs. None recovered the
87 absent candidates. The same 395 base and 949 followers remained, 1072
excluding actions and 266 currently untyped. No concrete changes or new
contracts (12 signatures). Legacy 1300. After three flat rounds on shape
and missing sites, switch to the 55 receiver failures.

### 523 — call-specific results for direct parameter returns

After definition and argument checks, evaluate the actual in caller scope
when the entire method returns a required formal. Exclude optional defaults
and other statements. Shop distinguishes two calls with different actuals,
unknown input and a late override. The direct path shortened the former
three-pass fixture to two passes, so the multi-pass test now uses a local
copy. Of 55 receiver stops, 25 are calls, 17 local reads, 7 implicit,
5 field reads and one constant. None moved. The four inputs retained
395 + 949, 1072 excluding actions, 266 currently untyped and 12 contracts.
No changed concrete types. Legacy 1300.

### 524 — join complete assignments at branch exits

Share local binding analysis between caller contexts and method results.
A top-level if, unless or case can supply a local only after all arms,
including else, end with its assignment and the write inventory contains
exactly those assignments. Shop checks incomplete exits, unknown inputs,
different names and later writes. All 17 local receiver stops remained:
11 had no indexed write and six had a call as their assignment source.
Together with 25 direct calls, this makes 31 call-sourced receiver stops.
Fixed four retained 395 + 949, 1072 excluding actions, 266 currently
untyped, 12 contracts and identical concrete results. Legacy 1300.

### 525 — call-specific conditional results

Join required actuals and literals across single-expression if, unless and
case bodies. Preserve implicit nil and reject writes, binding, escaping
returns in branches and unknown arms. Shop checks these boundaries.
Among 31 call-sourced receiver stops a diagnostic replay saw 22 missing
method facts, three missing parameter facts, one missing field fact,
two library paths, one missing lookup and two unclassified stops.
No receiver recovered. The four inputs retained 395 + 949, 1072 excluding
actions, 266 currently untyped, 12 signatures and unchanged concrete types.
Legacy 1300. After three flat receiver rounds, shift upstream to deriving
method results reusable by multiple callers.

### 526 — share class objects across method boundaries

Of 22 missing method facts traced at receiver failures, nine ended in
constant reads, five in conditionals and eight in calls. Retain a resolved
class constant as an internal singleton result for downstream dispatch.
Do not score the singleton itself. Shop checks two consumers, an unknown
alternative and a late constructor. Four inputs held one method fact
containing a singleton. All 31 call-sourced receiver stops remained.
The same 395 base and 949 followers remained (1072 outside action returns,
266 currently untyped), 12 contracts and no changed concrete types.
Legacy 1300.

### 527 — ordinary constants initialized by calls

A unique ordinary constant assigned through an attribute writer takes
the literal RHS on normal completion. Exclude safe navigation and unknown
values. For constant-rooted constructors and contracts, keep final-table
predictions pending because A starts after initialization. Shop checks
writer results, late replacement and exclusion of pending constructors.
Nine blocked uses traced to call initializers. Six had final-table
candidates and three had implicit receivers. Eight candidate constants
across all inputs, none promoted. Fixed four retained 395 + 949, 1072
excluding actions, 266 currently untyped and 12 scored contracts. No
changed concrete results. Legacy 1300.

### 528 — shared exit expressions with caller-specific arguments

Cache each eligible definition's explicit returns and tail expression.
Substitute actuals separately at each call and require every exit to be
known. Reject writes, optional parameters, escaping scopes and handlers.
Shop covers early nil, nested exits, different actuals, unknown arms,
reassignment and multiple return values. Two definitions reached the
multi-exit cache on four fixed inputs. The same 395 base and 949 followers
remained (1072 excluding action returns, 266 currently untyped), 12
contracts, unchanged concrete results and legacy 1300. Three rounds of
shared returns produced no gains. Move to the 136 external-call stops.

### 529 — resolve pinned gem overloads at individual calls

For non-block positional calls with verified definition identity, use the
pinned gem's own signatures and match arity and literal arguments. Retain
the union when ambiguous. Reject signatures originating outside the gem.
Shop tests selection, ambiguity, wrong arity and core signature leakage.
Of 136 external-call stops, 120 had one indexed method. Two contained
a site reaching the new check (one unverified path, one missing signature
directory). Across all inputs 197 call offsets failed path checks and
256 lacked signatures. At least 34 indexed bodies contained keyword
arguments. Fixed four retained 395 + 949, 1072 excluding action returns,
266 currently untyped, 12 signatures and unchanged concrete results.
Legacy 1300.

### 530 — keyword-aware fixed contracts and ten-round review

Split explicit symbol keywords from positional arguments for native and
pinned gem calls. Require mandatory keys and reject unknown extras without
keyword rest. Defer duplicate or dynamic keys and ambiguous positional hash
conversion. Shop tests required and optional keys, literal expansion,
missing and extra keys, duplicate keys and ambiguous overloads.

At 393 decisions the four fixed inputs retained the same 395 base and
949 followers, 1072 excluding actions, 266 currently untyped, 12 contracts
and unchanged concrete results. Legacy 1300. Across all calls, checked gem
offsets rose from 453 to 653 (275 unverified paths, 378 without signatures).
Of 136 external-call stops, three contained checked sites, up from two.

Rounds 521–530 gained zero in either column. More call shapes alone failed
to supply contracts. Next separate unavailable sources from path mismatches
and verify pinned source identity before any use of library bodies.

### 531 — verify exported Bundler Git sources

With KEYSTONE_GIT_CACHE pointing to a local directory of fetch-<checkout>
repositories, match package and revision against the lockfile, then compare
the exact source bytes to the blob at the full revision. Disable lazy fetch.
Do not trust an unchecked Git signature tree. Shop tests missing, matching
and changed files. The cache is optional and no application is started.

Of 275 previously unverified call offsets, 264 matched but had no bundled
signatures. Eight layouts remained unsupported and three paths unverified.
No missing source among matched layouts. All three checked external stops
now lack signature files. Fixed four retained 395 + 949, 1072 excluding
action returns, 266 currently untyped and 12 contracts. No changed concrete
results. Legacy 1300. Three flat rounds end signature matching. Next use
verified Ruby bodies to establish normal return types without signatures.

### 532 — normal exits of unsigned gem calls

For a verified gem file without signatures, require a unique direct def
at the recorded line and name, match the actual arguments, and join all
explicit and implicit exits. Permit literals and the nominal receiver for
self. Keep ambiguous definitions and unknown exits unresolved. Shop covers
self with nil, arity mismatch, unknown arm and line mismatch.

Of 642 call offsets none resolved. First blockers were control restrictions
278, other exits 156, no body 103, other block 63, argument shape 31,
attribute site 6 and computed name 5. Fixed four retained 395 + 949,
1072 excluding actions, 266 currently untyped, 12 signatures and unchanged
concrete results. Legacy 1300. Next separate independent block effects
from actual control transfers in gem bodies.

### 533 — independent blocks in verified gem methods

For a checked direct call, permit internal blocks without nonlocal returns.
All exits must still be literals or self. Block-dependent tails, break,
handlers and other prior control barriers remain excluded. Shop covers
discarded and predicate blocks, a consumed tail, nonlocal return, break
and the unchanged external-token path.

Paired replay with KEYSTONE_GIT_CACHE on the four fixed inputs moved
257 of 278 control stops: 129 to unknown exits, 104 to shape and 24 to
resolved. One additional reached call resolved, for 25 total. Four new
conditional base results matched product true (zero differences). All four
were previously followers. With 4 A decisions, 144 external, 173 slot and
72 checks, one new follower entered and no location left. Thus 395 + 949
became 399 + 946 = 1345, 1073 excluding actions and 266 currently untyped.
No new unconditional results. Twelve shared signatures. Legacy remains
1300/1028/262. Next distinguish the argument shapes blocking 135 calls.

### 534 — trailing keyword hash at gem calls

For a verified Ruby method without keyword parameters or keyword rest,
count statically nonempty keywords as one positional Hash. Require the
resulting arity to fit and do not infer any hash contents. Shop checks
required, optional and rest positions, dynamic and empty expansions,
keyword rejection and missing arguments.

Paired four-input replay moved 133 of 135 shape failures: one more call
resolved (26 total) and 132 reached unknown exits (417 total). Two
forwarding failures remain. The same 399 base and 946 followers remained
(1073 outside action returns, 266 currently untyped). No changed concrete
types or new contracts (12 signatures). Legacy 1300. Next trace the values
returned through local assignments in verified gem bodies.

### 535 — local values at verified gem exits

Follow direct, unique local assignments before each read, including
chains and explicit returns. Reject conditionally executed assignments,
captured writes, compound updates and reflection. Shop also checks a
terminal assignment and an unknown RHS. The four-input paired replay
retained all 26 resolved calls and 417 unresolved exits. First unknown
expressions were calls 239, field memoization 99, local reads 58, logical
or 9, forwarding super 8, explicit super 2 and logical and 2.
The 399 base and 946 followers stayed identical, 1073 excluding action
returns, 266 currently untyped, 12 signatures and no changed concrete
types. Legacy 1300. Next follow nested calls with verified destinations.

### 536 — nested dispatch in verified gem returns

Resolve a nested call on self or a known literal/local receiver through
the frozen table. Check pinned contracts or one further verified Ruby
body, without evaluating gem expressions in the caller's lexical scope.
Union receiver alternatives and require every exit. Shop covers a helper
return, native signature, late override, cycle and unknown branch.
The paired four-input replay retained the same 26 resolved gem calls and
417 unknown exits. No base or follower membership changed (399 + 946,
1073 excluding actions, 266 currently untyped), 12 signatures and no new
concrete differences. Legacy 1300. Three flat rounds after 533 close this
line of work. Next revisit blocked dependencies requiring call review.

### 537 — verify review paths from caller context

Follow a terminal call after local assignments and allow contiguous
multi-step review paths. Require all known receiver alternatives to reach
one indexed definition and depend on its return slot. Reject other exits,
blocks and handlers. Shop tests an alias, late replacement, reassignment
and an early return. No route was replaced in four inputs. Of 72 paid
reviews, three were memo checks and 64 lacked a typed path root. Five
had a typed root and application lookup, four with one value edge and
one with three. Lookup alone does not establish the returned expression.
Same 399 + 946, 1073 excluding action returns, 266 currently untyped,
12 signatures and unchanged concrete results. Legacy 1300.

### 538 — trace returned aliases back to checked calls

Among five typed roots, three terminal calls lacked a verified receiver
producer, one result passed through a local and one had multiple exits.
Follow unique dominating assignments from a final local read, preserving
the controls on reflection, alternate exits and writes. Shop checks an
alias chain, reassignment, conditional initialization and binding.

Four inputs replaced one review path with a callee dependency. Replay
still selected 72 reviews. One parameter left the follower set and a
method entered. Neither was the rewritten row. No concrete type changes.
Base 399, followers 946, 1073 excluding actions, 266 currently untyped,
12 signatures, legacy 1300. Next verify receiver-producing calls.

### 539 — verify receiver producers taking an options hash

For an implicit or self call producing a known receiver, verify the
indexed definition and positional shape including a trailing keyword
hash. Require the same producer as the recorded root. No hash contents
are inferred. Shop checks the resulting callee dependency, wrong arity,
dynamic expansion and a late producer override.

Two identical fixed-input replays. Replaced review paths rose from one
to four. Selected checks fell from 72 to 69, with four A decisions, 144
external and 176 slot decisions. All 399 base results and 946 previous
followers remained. Two new conditional followers give 1347 total,
1075 outside actions and 267 currently untyped. No unconditional gain,
new concrete labels or new signatures (12). Both gains are structural;
no additional product type comparison was possible. Legacy 1300/1028/262.

### 540 — ordinary application options and ten-round review

Use one opt-in positional hash matcher for app dispatch, reviews and gem
shape checks. Keep the hash opaque and bind other fixed slots normally.
The original matcher defaults remain unchanged. Shop covers optional
and required slots, unknown expansion, keyword rejection and wrong arity.
Paired replay at 393 retained both sets (399 + 948, 1075 excluding actions,
267 currently untyped), 12 signatures and unchanged concrete labels.
Legacy 1300/1028/262.

Rounds 531–540: A rose from 1344 to 1347. Independent blocks in checked
gem bodies gained one in 533. Verified options-hash receiver producers
gained two in 539. Net reviews 72 to 69, non-action count +3, currently
untyped +1. Only one remaining non-memo review has a typed root. The
other 65 include 38 starting at external results. Shift from call shape
to proving the types of missing roots shared by several reviews.

### 541 — reflected model and bundled contract opportunities

Use ReflectedRoots.measure on the post-dispatch rows, selected decisions,
per-app facts, demand maps, project directories and bundled contract
directory. Only read raw model declarations from facts.json. Do not use
inferred product labels. Replayed d940e52d8 and current separately.
Of 194 unpaid external leaves in each replay, 72 matched generated model
declarations (27 non-polymorphic associations, 26 scopes, 19 columns).
31 matched bundled typed owner or answered_by and message. Querying had
20 leaves without model identity, four overlapping bundle matches. Broad
union 119, unmatched 75. This is a candidate screen, not exhaustive enum
or query resolution or verification of body premises.

Among 579 historical review-dependent targets (578 now), 105 had a
first-step review rooted in one of these association (31), scope (32)
or Querying (43) candidates, one shared. No first-step root was confirmed
as a model by existing nominal facts. Other targets remain unclassified.

| Current replay, review edges kept | Supplied leaves | Base | Followers | Total |
| --- | ---: | ---: | ---: | ---: |
| Official A | 0 | 399 | 948 | 1347 |
| Model candidates | 72 | 400 | 950 | 1350 |
| Bundle candidates | 31 | 409 | 949 | 1358 |
| Broad union including Querying | 119 | 413 | 952 | 1365 |

Optimistic grants supply availability only, at the same 393 budget.
These are replays under the existing selection policy, not optimal bounds.
No additional scored evidence. Legacy 1300/1028/262, A 1347/1075/267,
12 signatures. Next check generated model edges separately.

### 542 — Reflected association reader contracts (separate trial)

ReflectedReaders.edges takes all external tokens, including paid ones. Require
unique model and association metadata, a loaded target model, exact generated
owner and original name in the late-filtered lookup, and the locked Rails
builder source marker. Assume normal association semantics including any
custom reader internals and subclass behavior. This is an additional contract,
not entailed by A. The 28 matched inputs (one previously paid) comprise 11
nullable singular reads and 17 collection proxies. Never infer a collection
element as the result. Supply only availability via OriginLimits.grant,
keeping review fees and reserving four decisions. The fixed replay gives
399 + 949 = 1348 (1076 excluding actions, 261 currently untyped), with
139 external, 170 slot and 80 review decisions. Reselection changes the
cohort, so the net gain of one does not imply one new concrete label.
No production types enter the matcher and no new concrete labels are
published. Official A remains 1347.

### 543 — Reflected scalar column readers (separate trial)

Use the reflected attribute type class after Reflect.unwrap, assuming
transparent wrappers and ordinary scalar casts on normal return. Ignore
reads, writes and null. Require an exact generated attribute reader on
the model, no late name, and a pinned Active Model code generator batch.
Leave time converters, arrays and custom types unknown. Each result admits
nil even when the schema does not. Supply availability as in 542, without
waiving dispatch reviews. Of 28 inputs (17 string, 8 integer, 3 boolean),
12 were already paid. Columns alone yield 412 + 947 = 1359, 1087 excluding
actions and 267 currently untyped (132 external, 174 slot, 83 review, 4 A).
Union with 542 yields 412 + 948 = 1360, 1088 and 262 respectively (127,
168, 94, 4). Neither trial publishes concrete labels or changes A. The
increase in the combined count comes with fewer currently untyped targets.

### 544 — Shipped contract body gate

BundledBodies indexes unexpanded shipped members using Contracts.standing
and per-gem boot body answers. Conflicting answers count as missing. No
product inference results are read. Of the 31 matches on the 194-input
boundary, 21 have a standing direct owner and 10 only indirect matches.
Over all extras, 54 direct (29 paid) and 19 indirect (9 paid) passed
at least one nonempty premise set. Standing uses the product's conditional
premise exceptions. It does not prove member eligibility, shape, return
type, receiver lookup, or absence of app withdrawals.

Granting availability to those 54 direct inputs only, with reviews retained,
gives 706 + 676 = 1382 (1109 excluding actions, 270 currently untyped).
Costs are 115 external, 170 slot, 104 reviews and four A decisions. This
is a sensitivity trial under reselection, not a new official score. No
concrete labels or shared signatures were added.

### 545 — Nullary shipped members

BundledNullary restricts the 54 direct inputs to unique, complete,
non-generated members with a nullary shape and a fixed nominal or boolean
return. Check configured withdrawals, late-filtered lookup, original name,
locked package and path, and the matching def line with no parameters.
The four project configurations withdraw no premises. The shape/definition
filter rejects 33 and the result filter rejects four. The remaining 17
inputs represent eight distinct owner/method keys and 25 distinct contract
assumption sentences. None is assumption-free. Tokens do not preserve
per-occurrence argument or block information. This gate does not certify
individual calls or the remaining product member guards.

Granting just these inputs in the separate availability trial yields
402 + 950 = 1352 (1079 excluding actions, 264 currently untyped), with
132 external, 161 slot, 96 review and four A decisions. No concrete labels
or signatures added to the official run.

### 546 — Explicit call shapes for shared nullary inputs

BundledSites checks every explicit same-name Prism call in the scanned
app input, including ambiguous receivers. Require at least one lexical
origin resolving to the owner via late-filtered lookup outside blocks.
For the 17 inputs, all 674 token/site pairs have no arguments or block.
568 match the lexical lookup. This does not certify runtime receivers,
implicit calls, or dynamic sends. No reviews are waived.

Filtering 545 by nullary shape and a witness retains all 17 and 1352
targets (1079 excluding actions, 264 currently untyped). Requiring equal
site and witness counts per token retains seven and yields 400 + 948 =
1348 (1076, 264) with 144 external, 173 slot, 72 review, four A decisions.
Both remain conditional on shipped assumptions and outstanding guards.
No new official labels. After three rounds the body/shape checks have not
moved A. Leave this family and investigate sharing receiver evidence.

### 547 — Reuse reflected results during nominal dispatch

ReflectedDispatch runs the 542 and 543 hypotheses at actual nullary sends
after owner resolution, preserving existing established answers. Cache by
owner and name inside one app. Count distinct offsets, including attempts
where a later step fails. No blanket external grants. The ordinary fixed
point tries 53 reader keys at 67 offsets, reusing 13 keys. Conditional
replay 400 + 948 = 1348 (1076 excluding actions, 267 currently untyped),
144 external, 176 slots, 69 reviews and four A. No net review saving.

After inference, the sole new single label (bool) matches the product.
Of 13 new internal unions, three match ignoring order. Nine allow nil
where the product says String. A representative getter forwards a NOT
NULL column without a default. Presence validation is not initialization.
The replay is wider for saved records, while applying the saved-only
answer to an unset new record would be wrong. One optional association
chain lacks the product's unsaved interface refinement. A plain model
in product notation denotes a saved row, so the nominal result alone is
insufficient for export. Keep all unions internal and separate from A.

### 548 — Short-circuit value flow

GuardedArguments and GuardedReaders split the evaluated left operand
of && and || into truthy and falsey alternatives. Keep ambiguous broad
types on both paths. Refine only depth-zero reads of the same stable
local inside the right operand, relying on the existing single-write
and binding checks. Never infer stability of a repeated method call.
The short-circuit value joins the evaluated right result. Unknown
reachable operands block the enclosing proof.

One distinct right operand completed in each four-app replay. Neither
produced a new target fact. Official A 399 + 948 = 1347 (1075, 267),
conditional reflected trial 400 + 948 = 1348 (1076, 267). Both use
144 external, 176 slot, 69 review and four A decisions. No new labels,
signature dependencies or discrepancies. Legacy 1300 (1028, 262).

### 549 — Stable reads after an early return

EarlyArguments and EarlyReaders narrow a local after a top-level
unless with no else and a mandatory return. Keep the early exit in the
result union. Only zero-depth reads after the guard qualify, with no
writes or one dominating assignment. Tests reject a conditional guard,
another variable, rebinding and binding access.

No read narrowed in either four-app run. No target facts changed.
A 399 + 948 = 1347 (1075, 267), conditional reader trial 400 + 948 =
1348 (1076, 267), each 144 external, 176 slot, 69 review and four A.
Legacy 1300 (1028, 262). Three rounds without official movement.
The guard needs an incoming type to refine. Of 770 active first-step
review occurrences with an identified source, just 12 have a fact and
433 start at untyped external tokens. ActionController is the largest
external owner namespace (93 occurrences). Shift to propagating
framework-provided receiver identities across controller entry points.

### 550 — Controller entry containers and ten-round review

ControllerEntries replays the nullary shipped contract and site checks
at controller sends, feeding only the returned container identity into
the fixed point. External values stay unknown. In the original graph,
90 of 93 controller first-step occurrences have a conditional receiver
(88 parameter containers and two cookie jars). Of those, 75 locate
the next definition, 15 do not. Three lack a receiver. These counts
are dispatch opportunities only. Do not waive a fee that also requires
a result. The fixed point attempted 68 distinct entry offsets, a separate
population. Conditional 400 + 948 = 1348 (1076, 267), reviews 69.
The new parameter fact has no parameter row in the product results.
The method return is a different slot. One comparison unavailable,
zero confirmed conflicts. No official new label.

541–550: A stayed at 1347, legacy at 1300. Neither the broad body
sensitivity gain of 35 nor the reader and entry trials establish new
official types. The controller trial gets a definition for most first
steps but only one more derived slot. Next separate container-preserving
returns from unknown payloads using checked library bodies, retaining
review costs where the result is not proved.

### 551 — Same-class construction at library exits

The pinned library evaluator already follows direct self exits. Add
self.class.new(...) on normal return only for a concrete nominal receiver
with frozen Kernel#class and Class#new, no block or safe navigation.
Keep explicit returns in the union. A different receiver, a replaced
constructor or an unknown alternative does not prove a common result.

Neither fixed replay reached a qualifying builder. Of the 75 located
first steps in 550, the pinned bodies end in another call for 50,
a conditional for 24 and a local read for one (occurrences, not distinct
definitions). No target fact changed. A 399 + 948 = 1347 (1075, 267),
entry trial 400 + 948 = 1348 (1076, 267), both 69 reviews.
Legacy 1300 (1028, 262). Next follow delegated returns with argument
binding and cycle rejection, without assigning types to payloads.

### 552 — Delegation inside pinned library bodies

DelegatedArguments and DelegatedEntries follow nested gem exits through
the existing pinned resolver. Match each argument vector, passing literal
types and unchanged formal reads only. Keep default expressions in their
own scope. Reject cycles and stacks beyond eight bodies. Retain all exit
checks and RBS proof dependencies. Unknown payloads stay unknown.

The fixed run attempted 17 distinct delegated body keys summed across
apps, or 31 with conditional controller entries. No exit consumed a
known forwarded argument. No target facts changed. A 399 + 948 = 1347
(1075, 267), entry trial 400 + 948 = 1348 (1076, 267), reviews 69 each.
Legacy 1300 (1028, 262). Three rounds with no official gain: close the
controller family. Next address the 139 field-rooted first steps with
no incoming type by connecting writes in separate initialization paths.

### 553 — Direct initialization writes

InitializedFields checks the boot lookup and file/line for initialize,
requires a single direct assignment, excludes early returns, competing
stores, reflective access and writers, and evaluates the RHS in the
existing fixed point. Preserve after-initialization, all-stores and field
identity premises. Only export single exact labels. The store index is
global by spelling, so unrelated classes can veto one another.

The 139 unknown field-rooted first steps have 83 distinct fields across
apps. Only three occurrences overlap the 22 eligible graph writes.
Two of the 22 already had facts. The remaining RHSs are 18 local reads
and two calls. No additional field resolved and no target fact changed.
A 399 + 948 = 1347 (1075, 267), controller trial 400 + 948 = 1348
(1076, 267), both 69 reviews. Legacy 1300 (1028, 262).
Next distinguish independent class hierarchies in the store index while
retaining vetoes for related classes and unknown writing contexts.

### 554 — Disjoint class owners for initializer stores

Exclude a competing direct write only if its active instance method
matches file, line and original name, both class chains reach BasicObject
and neither includes the other. Leave module, block, incomplete hierarchy,
dynamic and writer vetoes in place. Eligible writes rise 22 to 39, with
overlap on the 139 first steps rising 3 to 8 occurrences.

A replayed twice at 405 + 948 = 1353, 1081 excluding action returns,
267 currently untyped. The same 393 choices (4 A, 144 external, 176 slot,
69 review) and exactly six changed graph rows. All six gains are
conditional on initialization, all stores, field identity, frozen dispatch
and the existing File.join RBS signature. No unconditional gains. Twelve
distinct signatures, 24 recorded contract keys including external tokens.
Legacy 1300 (1028, 262). Separate controller trial 1354 (1082, 267).

After inference, all six new String labels differ from String | nil.
Each sibling initializer directly assigns the normal File.join result.
The shared base reader does not itself guarantee a write. Under the
post-initialization and store premises the product union is conservative
for these six subclasses. Do not generalize to the base class, a read
before initialization, or a bypassed constructor.

### 555 — Inherited field readers at concrete sends

Resolve a nullary reader through the actual nominal receiver's ancestor
chain. Check a single explicit instance variable exit at the indexed
definition location and use the receiver's initialized field. Reject
initialization-time reads, competing or late definitions and missing
subclass facts. Keep inherited attr_reader expansion in a separate
standard_reader_at_load trial as in 505.

Eight known initialized fields have a same-name inherited macro reader.
No evaluated send used a concrete subclass field in either replay.
An implicit send inside the shared base body still sees the lexical
owner. Do not assign a subclass field to that owner's method slot.
Both replays 405 + 948 = 1353 (1081, 267), reviews 69, legacy 1300
(1028, 262). No changes in target facts. Next carry concrete receivers
into inherited app bodies without changing the base method summary.

### 556 — Call-specific self inside inherited app bodies

InheritedCalls follows nullary exits on the concrete nominal receiver
through verified inherited definitions, preserving each explicit return.
Reject unsupported exits and cycles. No subclass result is published
on the ancestor method. Shop tests distinguish two subclasses and keep
the base summary intact.

Four distinct receiver/definition pairs entered the evaluator across
the fixed apps. None completed. No inherited reader link fired, including
under the extra macro premise. Both 405 + 948 = 1353 (1081, 267), 69
reviews. No changed facts. Legacy 1300 (1028, 262). Defer this narrow
family. The larger remaining opportunity is argument-to-field flow:
23 of the 35 unresolved eligible initializer RHSs in 554 were local
reads. Revisit these together with the 112 untyped parameter-rooted
first steps, preserving every possible caller.

### 557 — Revisit blocked argument paths with the nominal caller index

Allow all-pass parameter rows containing a blocked binding, constructor,
external call, complex call or argument shape to use the existing all-call
matcher. Keep reviews, non-pass inputs and availability-only paths intact.
A single changed graph row had five argument-shape stops. All five indexed
calls pass a symbol at the matched position. The post-decision product
comparison agrees. Conditional on call coverage, body and dispatch identity.

A 406 + 948 = 1354 (1082, 267), legacy 1300 (1028, 262). Reselection
changed one choice, with costs unchanged at 144 external, 176 slot, 69
review and four A. Twelve signatures. No unconditional gain.

The gain is outside both starting groups. For 23 initializer local reads,
eight corresponding parameter lookups hit dynamic construction, one a
subclass and 14 had no recorded barrier. Of 112 parameter-rooted first
steps, 24 hit missing call context, 17 absent calls, 11 unknown actuals,
four receiver and two lookup failures, 54 outside the reported barriers.
Next recover contexts for calls inside blocks without assuming stable self.

### 558 — Self-independent sends in blocks

Keep a separate argument context for block and lambda calls whose
receiver is independent of self and local bindings. Require the selected
actual to pass the same check. Check default expressions in the callee
and retain ordinary dispatch, arity and all-caller checks. Do not use
the new context as evidence for an implicit receiver.

Across four apps, 305 syntactic receiver candidates but zero new
parameter/actual matches. The 24 context stops remain. A separate
first-missing-site scan of eligible parameter roots finds 25 occurrences
(including sites that can fail earlier), 20 with implicit receivers.
A 406 + 948 = 1354 (1082, 267), legacy 1300 (1028, 262), 69 reviews,
12 signatures and no changed target facts. Next test whether a checked
yielding implementation preserves self for implicit block sends.

### 559 — Direct yield and implicit receivers

YieldingContexts requires a literal block, an app or pinned gem definition
matching the table, an argument match and a direct yield. Reject block
capture, forwarding, super, reflection and nested scopes. Only restore
self for immediate block calls, retaining the independent actual checks.
Shop covers direct yield and escaping or nested blocks.

No new implicit context matched. Of the 20 implicit occurrences from
558, five encounter a method boundary first. Of the 15 with a block,
nine hosts have a call as receiver, five a local and one is implicit.
This pass only resolves lexical self and constants as hosts. No new
target facts. A 406 + 948 = 1354 (1082, 267), legacy 1300 (1028, 262),
69 reviews and 12 signatures. Defer the small block subset and return
to the 54 parameter-rooted occurrences outside the caller diagnostic.

### 560 — Re-evaluate linked but unresolved actuals

Revisit unresolved pass-only rows even when the original inputs already
point to source slots. Require the indexed caller checks, a matching
number of distinct covered call offsets, and retain prior premises.
Counts alone cannot establish completeness. Keep the all-calls premise,
and never drop reviews or availability-only inputs. Shop tests exercise
multiple callers, missing values, incomplete coverage and a retained gate.

Of 54 first steps outside the previous diagnostic, 33 now reach it:
22 stop at actual evaluation, eight at context and three at receiver.
21 remain outside. No new facts. A 406 + 948 = 1354 (1082, 267), legacy
1300 (1028, 262), 69 reviews and 12 signatures.

551–560: A gained seven, six conditional initializer fields in 554
and one conditional parameter in 557. Non-action count rose by seven
and current untyped coverage stayed at 267. Three rounds without a gain
close caller recovery. Next investigate the method and field producers
that feed reviews with no established root, keeping the unknown input
distinct from the receiver of an intermediate call.

### 561 — Reconstruct missing receiver paths at return sites

When a sole return path stops at a receiver with no source, re-evaluate
the receiver in its indexed lexical context. Require one checked app
destination across all variants and preserve its return slot as a
dependency. Never publish the receiver type as the result. Tests retain
unresolved values and late overrides as barriers.

Of 115 candidates, 18 lacked a supported exit, 96 did not establish a
usable destination and one linked a class-side constructor wrapper to
an instance result. The chosen callee return decision supports the
wrapper. Reselection changes one choice with no lost targets. Both
slots are currently untyped. This is structural propagation, with no
new concrete label for comparison. A 406 + 949 = 1355 (1083, 268),
144 external, 176 slot, 69 review and four A decisions. Twelve signatures.
Legacy 1300 (1028, 262). Next handle several return paths while requiring
a proof for every branch.

### 562 — Complete return alternatives

CompleteExits expands explicit returns and tails of if, unless and case,
including implicit nil. Replace a stopped receiver row only when each
alternative is a literal or a checked application return dependency.
Unsupported control flow and unknown alternatives leave all original
reviews intact. As elsewhere, structural availability does not publish
a concrete union.

Of 163 stopped return rows with reviews, 34 had multiple syntactic
alternatives. None passed every check. No changes in selected decisions
or derived targets. A 406 + 949 = 1355 (1083, 268), 69 reviews and
12 signatures. Legacy 1300 (1028, 262). Defer this small subset. Next
revisit missing call roots through intermediate library receiver types.

### 563 — Intermediate library containers after nominal calls

IntermediateCalls retries a failed receiver expression using its resolved
inner nominal receiver and the pinned core or gem RBS matcher. Require
every receiver alternative, reject unsupported calls and restore proof
state before retrying. Erase Array/Hash parameters only to dispatch the
next call. Never publish that erasure as a field, argument or return type.

One of 341 distinct retry offsets resolved. The last observed barrier
for the others was receiver evaluation (241), lookup (36), gem signature
(62) or core signature (one). A method returning text feeds String#split
and then Array#size. Two more shared signatures (12 to 14) support one
new Integer label, matching the product after inference. No unconditional
gain. Exactly one graph row changed, with identical selected decisions.
A 407 + 949 = 1356 (1084, 268), 144 external, 176 slot, 69 review and
four A. Legacy 1300 (1028, 262). Next test the same dispatch-only rule
for container exits in pinned gem bodies without usable signatures.

### 564 — Unsigned gem containers as intermediate receivers

For pinned gems without signature files, require one matching definition at
the recorded line, compatible arguments and literal containers on every
ordinary exit. Retain body and exit assumptions without charging an RBS
signature for that step. None of the 62 gem offsets passed. All four graphs,
selected inputs and inferred labels stayed unchanged from 563. With A the
result remains 407 + 949 = 1,356 (1,084 excluding actions, 268 untyped),
14 signatures and 393 decisions including four definition assumptions.
Next follow the unresolved receiver inputs, the largest remaining group (241).

### 565 — Implicit receivers for intermediate dispatch

Resolve implicit self and explicit self using the enclosing class and
method side. Leave module contexts unknown. Of 353 final implicit retry
offsets, 193 reached unsigned gem bodies, 99 stopped at lookup, 60 lacked
a receiver and one stopped at core signatures. None established a new
container. Nested calls may share start offsets, so these are diagnostics,
not a matched reduction of the prior 241. The four graphs and decisions
were identical to 564 (1,356 with A, 14 signatures, no new discrepancies).
Next track distinct call spans and propagate container shape through
complete application argument paths.

### 566 — Container parameters for receiver lookup only

After the existing call coverage and binding checks, keep a separate
receiver set when every input is a known array or hash. Carry the call
assumptions and proofs, reject rewritten parameters, and never install an
erased parameter label. One parameter qualified across four apps and none
was needed for a new dispatch. Graphs, decisions, labels and 14 contracts
were unchanged (407 + 949 with A). Retry diagnostics now key on both ends
of each call and include actual arguments. Of 497 unresolved receiver
spans, 301 had another call as input. Counts cannot be compared with the
previous start-only offsets. Three container extensions since 563 have
produced no new scored type. Move to non-container intermediate call
results, retaining unknowns for incomplete signatures.

### 567 — Non-container RBS intermediate dispatch

Walk optional and union return nodes in the retry path and allow named
singleton objects, Set and Proc as dispatch inputs. Keep all alternatives,
reject unknown members and retain the original scored selector. No graph,
decision or label changes across four apps (1,356 with A, 14 signatures).
Among 301 calls waiting on another call, the immediate inner retry stopped
at a receiver in 162, an unsigned gem body in 105, lookup in 31, core in
one and outside retry coverage in two. These are outer spans, not distinct
definitions. Next target the 105 gem-body cases with all-exit nominal
proofs, without adding contracts for unavailable signatures.

### 568 — Complete nominal exits for pinned gem calls

Use the recorded line and name, argument binding and ordinary-control
checks before expanding explicit returns and conditional tails. Preserve
missing else as nil. Allow self, literals and unwritten formals bound to
literal actuals or defaults. Reject any unknown exit. Of 105 outer spans
waiting on unsigned gem bodies, 51 lacked a unique matching def, 51
stopped at instance variable memoization and three at another call. No
change to the four graphs, decisions or labels (1,356 with A). Next try
the definition group using statically named generated bodies, retaining
unknowns for ambiguous generators.

### 569 — Statically named generated gem methods

Match a unique block at the recorded line, an explicit method name and
compatible arguments. Reject captured reads and nonlocal control. Of the
51 unmatched outer spans, 37 had no indexed call block at that line, 11
used another block form and three had nonliteral or indirect names. No
new dispatch. All four graphs, 393 decisions and derived sets remained
unchanged (1,356 with A, 14 signatures). Close the three no-gain signature
and definition retries. Next investigate the separate 51 memoized exits:
a known right-hand side alone cannot establish the prior stored value.

### 570 — Prove both sides of memoized gem exits

An immediately adjacent literal write to the same field establishes
the prior value under ordinary sequential execution. Keep truthy stored
alternatives and require every RHS result, retaining nested proofs.
Neither side was established for any of the 51 outer spans. The RHS
was a begin expression in 47 and a call in four. Expanding begin alone
cannot clear the missing prior state. The graphs, labels, decisions and
14 contracts were unchanged from 569.

561–570: A rose from 1,354 to 1,356 (excluding actions 1,082 to 1,084,
currently untyped 267 to 268). One structural dependency in 561 and one
concrete Integer matching the product in 563 supplied the gain. Legacy
stayed at 1,300. The last seven rounds produced no gain. Change the
question from recognizing more exit syntax to whether complete writer
sets and independently established initializer facts can prove prior
state. Definition stability alone cannot justify this inference.

### 571 — App initialization before a gem memoized read

Look up the exact receiver's own app initializer at the recorded
location. Require an unconditional first literal store, no competing
indexed write or visible setter, and a complete RHS for prior executions
of the memoized store. Initialization, field identity and complete store
coverage remain separate premises from A. The app index alone cannot
prove the absence of external stores. Of 51 outer spans, 50 stopped at
the app initializer check and one at receiver eligibility. None reached
the writer check. All four graphs, selections and labels were unchanged
(1,356 with A, 14 signatures). Next try ancestor lookup with pinned gem
initializers before leaving this group.

### 572 — Inherited gem initializer lookup

Follow the receiver's recorded ancestors to the pinned initializer and
require a unique matching body. Check an unconditional first literal write,
the same-file memo site and competing stores, retaining the separate
initialization and all-stores premises. Of 51 spans, 50 reached a gem
initializer but none established the initial value. One receiver was
ineligible. All four graphs, selections and inferred labels were unchanged
(1,356 with A, 14 contracts). Close 570–572 with zero gain: neither the
stored value nor the RHS had adequate evidence. Next revisit structural
app dependencies from 561, asking whether unresolved receiver inputs can
be carried as explicit slot dependencies instead of requiring concrete
values up front.

### 573 — Preserve unresolved formal and return dependencies

For receiver-stopped returns, expand direct assignments and dominating
single local writes before joining all branches. Retain unwritten formal
slots and verified callee returns as dependencies. Include rows without
review gates while continuing to reject unrelated gates. A missing slot
or unresolved call blocks the entire substitution. Of 209 return rows,
138 reached input checks, 71 stopped earlier and none linked. The four
graphs, selections and labels stayed unchanged (1,356 with A, 14
signatures). Next carry complete actual-to-formal dependencies into
parameter rows, where multiple callers can share one unresolved source.

### 574 — Deferred actuals with a common source

Reuse the all-calls, binding and dispatch checks. Keep a source slot
outside the type fixed point when every matching argument resolves to
the same unwritten formal or verified app return. Reject missing slots,
conflicting inputs and unrelated prior sources. In four apps 49 formals
had one deferred source. 47 already had exactly that dependency and two
had other unstopped paths, which were preserved. Zero edges installed.
Repeat measurement was byte-identical. Graphs, decisions, labels and
14 contracts remained unchanged (1,356 with A). Next handle complete
sets of distinct sources rather than requiring a single shared slot.

### 575 — Keep all distinct deferred actuals

Represent every distinct unresolved formal or checked return and every
known concrete alternative as separate pass edges. Require all slots to
exist, all matching calls to bind and all prior dependencies to survive.
Concrete labels still require agreement. Nine additional multi-input
batches were complete and two replaced stopped rows. One had both inputs
already selected, the other still lacked one input. With exactly the same
393 decisions and no lost targets, A increased to 407 + 950 = 1,357
(1,085 excluding action returns, 269 currently untyped). Legacy remains
1,300 (1,028 and 262). The gain is structural, conditional on dispatch,
body identity, all callers and two slot decisions. No new concrete label
or discrepancy. Four A decisions, 144 external, 176 slots, 69 reviews
and 14 signatures. Next expand alternatives within a single actual while
requiring every branch to supply a source.

### 576 — Multiple inputs within one actual argument

Expand conditional and case expressions, including those reached by a
dominating local write. Restore the caller context between arms, include
nil for missing alternatives and reject unknown arms or nonlocal exits.
Only one actual reached this retry across four apps and it did not yield
a complete set. Graphs, selections and labels were unchanged from 575
(407 + 950 with A, 14 signatures). Defer this low-volume path. Next try
retaining verified field slots as unresolved inputs to formal parameters.

### 577 — Transfer from a verified unresolved field

Reuse the exact initializer and isolated-store checks before keeping a
field as a deferred actual. Exclude class methods, initialization itself,
dynamic writes and missing slots. Preserve initialization, store coverage
and field identity as premises. Four-app retries saw 14 reads of 13 field
slots. None passed the store checks. Graphs, labels and decisions were
unchanged (1,357 with A, 14 signatures). Defer this small group. The
next question is whether call contexts excluded before binding can
supply complete inputs, rather than more leaf-specific retries.

### 578 — Lexical calls in defaults and method exception regions

Index lexical self and independent receivers in parameter defaults and
method-level begin bodies. Stop at nested scope boundaries, reject
reflection, and use the restricted block argument path so local writes
never acquire unjustified dominance. Added 453 begin and 25 parameter
start offsets. One additional internal formal set contained both true
(default) and false (explicit). No matching product inventory entry,
so this is not a confirmed match or a new untyped target. No graph or
decision change (1,357 with A, 14 signatures). Next use the existing
graph boolean join for complete argument sets with both truth values.

### 579 — Publish exhaustive boolean formal joins

Use Graph.answer on complete multi-valued argument batches restricted
to true, false and bool. Keep all prior premises and exclude review
and free-result placeholders. One internal pair of true and false now
yields bool under fixed definitions, body identity and all calls.
The product has no matching parameter in either inventory or raw results,
so this is uncomparable and outside the current-untyped mask. No other
graph row changed. Same 393 decisions, one gained and none lost. A is
408 + 950 = 1,358 (1,086 excluding actions, 269 untyped), 69 reviews
and 14 signatures. Legacy remains 1,300 (1,028 and 262). Next check
whether complete boolean joins at method exits can feed downstream calls.

### 580 — Boolean method exits through exception handlers

Ordinary statement bodies already join truth values. Extend the fixed
point to method-level exception bodies, checking the normal or else
tail, every rescue tail and every explicit return. Exclude ensure,
nested scopes and nonlocal control. Do not carry ordinary local writes
into handlers. Of 84 definitions, 23 failed control checks and 61 had
unknown exits. No graph, decision or label changes (1,358 with A).

571–580: A gained two, from 1,356 to 1,358. Non-action coverage rose
from 1,084 to 1,086 and current untyped from 268 to 269. One transfer
required two selected sources in 575. One boolean formal in 579 lacked
a product comparison row. Legacy stayed at 1,300. The gap is 2,183.
The largest recorded argument barrier was receiver resolution (221),
ahead of absent calls (197) and context (171). Next ask whether receiver
class sets can be proved from complete caller inputs before the exact
parameter type is known. Unknown sources must still block dispatch.

### 581 — Mixed receiver sets before exact parameter typing

Retain container and ordinary nominal alternatives from complete call
batches for dispatch only. Retry earlier callers until no more receiver
parameters are found. Require lookup on every alternative and never
install the erased set as a label. No mixed set was established in the
four apps. The 221 receiver barriers included 64 calls, 24 locals assigned
calls, 52 implicit receivers and 40 field reads. Only 25 were local reads
without a write. Graphs, labels and decisions remained unchanged (1,358
with A, 14 signatures). Next target the 88 direct or local call results,
preserving all possible result classes at intermediate dispatch.

### 582 — Receiver classes across mixed app exits

For indexed app calls with matching arguments, recover dispatch-only
classes from all normal exits. Follow dominating writes, preserve actual
self, and evaluate unwritten formals in the caller. Reject incomplete
branches and late definitions. Of 88 parameter barriers involving a call
result, 36 lacked the inner receiver, 32 stopped at app dispatch or
body checks, 11 at unsigned gem bodies and nine at lookup. All four
graphs, decisions and labels were unchanged (1,358 with A, 14 signatures).
Defer these small subgroups. Next address the 52 implicit receivers
without assuming that a module determines self.

### Product-seeded experiment

Run `ruby product_run.rb` with four groups of six paths. Each group supplies
the frozen source root, structural lookup project, test definition snapshot
(directory containing out/table.json and out/load.json), frozen gem tree,
fresh product project and previous product project. Keep the target IDs and
structural lookup unchanged across versions. The product inventory is read
after dropping DB-only owners. The two controls use identical targets and
decision prices. One withholds all product seeds. An accepted product type
is an opaque conditional premise, including the product's own assumptions.
Interface-only, void, missing and excluded rows are separate. None are seeds.

Zero uses the pre-definition graph. At 393, four decisions buy fixed
definitions after eager load, one for each app. An unchanged reload is
assumed equivalent. Other costs are one per chosen untyped slot, external
result contract, explicit review token or outstanding dispatch edge. A memo
review already pays for its dispatch. The solver maximizes additional
locations, excluding chosen ones. Replay records symbolic type variables
for paid inputs, never proposed Ruby types. A paid review has no type.
The result describes conditional reachability, not validated annotations.

The four idealizations apply only to the frozen graph. Receiver assumes
the best case of unique successful lookup under fixed definitions with
a usable result at every receiver hole. The lookup-only control removes
confirmation costs without supplying these results. Caller completes
missing calls with usable inputs. Context completes formal and actual
binding shapes. Result supplies unresolved call expressions, external
return contracts and nonliteral untyped method results used as sources.
Client reviews remain payable unless the receiver ideal discharges them.
A product seed takes precedence. Missing storage, unrelated stops and cycles
without a root remain blocked. Direct oracle locations are removed **before**
optimization, even when multiple holes feed one location. They may still
supply downstream locations. Gross is a diagnostic for the same selection,
not the score. Excluding directly supplied locations changes the eligible
set, so downstream counts need not be monotone in the idealizations.

### Checking incoming calls

Run `ruby product_callers.rb` with the same six paths per app as product_run.
This experiment only replaces a missing caller input on a required positional
parameter. It checks every syntactic candidate, including names seen outside
method bodies. Templates are screened but cannot certify dispatch. Unmatched
registrations, unresolved receivers, unsupported shapes and incomplete actuals
keep the original stop. Constructors require ordinary Class#new and the
initializer's definition position. A nominal product receiver also requires
the same indexed definition on every recorded subclass. Its proof contributes
premises and no argument type. Coverage of the caller set remains a separate
decision per definition, including unseen calls, dynamic entry and unreadable
files. Each nested argument producer also costs a review. No execution
observations are used to infer values.

The four-app run on the first product snapshot had 100 untyped required
arguments without a visible call. There were 16 with no candidate, 30 with
an indirect mention or unsupported shape, 51 without full destination
verification and 3 with verified destinations but incomplete actuals.
No input passed every check. The score remains 250, including 204 symbolic
results, with 389 decisions. The candidate scan makes no product edits.

The planning bounds answer a different question from the forced input
table. If an implementation could prove all destinations in one family at
no extra cost, how many could it reach, including those destinations?
Replace only rows whose complete set of stops in the projected product
graph belongs to that family and recompute at 393. For receiver and
call-result rows the bound is 588 (+338), for expression flow 419 (+169)
and for binding 370 (+120). This optimistic relaxation drops any remaining
inputs on each replaced row. None of its placeholders count as evidence.

### Product-backed send chains

Run `ruby product_chains.rb` with the same four path groups. Source ranges
match both endpoints and retain the actual argument nodes for fixed RBS
resolution. Each round uses the preceding round's concrete proofs. An
intermediate inferred type is justified by its original product and review
leaves, never by the ability to pay for an unrelated annotation. Unions need
all arms. A product class is an upper bound. A visible override or delayed
definition on a recorded subclass blocks the lookup. An indexed final app
return or existing verified external input may be transferred symbolically.
The receiver does not supply the result. Each successful round removes at
least one pending destination. The process stops when none can be removed.

On the frozen four-app cohort, 334 destinations were in scope. There were
301 unknown roots, 21 unresolved first calls, 5 later stops and 1 alignment
failure. Six paths closed, with 6 additional targets and none lost. The
score rose from 250 to 256 at 393 decisions. Of 209 symbolic results, 5
were new. The other new result used two fixed overloads, the product and
the fixed-definition premise. Conditions by location are tracked separately.
On the earlier 898-location review cohort, the literal test recovered 16.
Six additional locations have finite boolean or nil alternatives. A nominal
bound alone is not counted as a finite set of concrete classes.

Validation masks 413 existing product types together, separate from scoring.
16 paths rewrote, 9 could be compared without a new type decision, 8 had
the same outer union after parsing, and one multiplication retained more
overloads than the product. The other 404 have no comparison. Agreement
does not establish correctness and no product annotation was emitted.

### Expressions and reaching definitions

Run `ruby product_slices.rb` with the six paths per app above. The scan
matches each stopped input to its original expression and retains all
other requirements and charges. The analysis tracks sets of reaching
values and computes only the leaves needed by the requested result.
A terminated branch cannot contribute to a subsequent read. A skipped
assignment retains the incoming value or nil. Opaque assignments,
unproved scopes, block captures with subsequent writes and partial
exception paths cannot silently supply values. A rest argument's element
type cannot stand for the container seen inside the method. Parallel
assignments require a literal RHS with no splat. The pre-write nil of
a field is included even if it might never be observed.

On the 166 selected rows, 11 expressions were connected. The total
moved from 256 to 263, with 9 newly reached and 2 displaced. There were
217 symbolic results. The holdout rebuilds the chain pass from scratch
with all 100 eligible product answers masked. A rest argument exposed
an element-versus-array error during development. The corrected rule
keeps this input unknown and has a regression test. The unmasked run
does not gain any credit from this check.
The corrected holdout had 34 comparable outputs, 9 equal and 25 with
additional nil. The remaining 66 were not checked. For the next step,
the relaxed ceilings are 472 for chains without a named external root,
430 for external inputs and 383 for formal binding. Missing receiver
alternatives, unverified library overrides and ambiguous splat expansion,
respectively, prevent treating these as actual gains.

### Product origins (round 5)

Run product_origins.rb with the same four input tuples as product_slices.rb.
The earlier passes run on their own scanner. Then solve the union of source
types and unknowns to a fixed point, including intermediate rows outside
the scored population. A pure cycle cannot supply a value. A review can
guard a transfer but cannot provide the transferred type. A block input
requires an invariant pinned yield signature and an unmodified binding.
Schema reader matches alone supply no type contract.

Eight intermediate rows were connected. Of the 205 targeted call chains,
178 still lacked a root, 21 stopped at the first send, five at a later
send and one lacked alignment. A downstream consumer gained a proof
via an intermediate interface row, without treating its interface as
a seed. Removing its product source or its review separately loses
that proof. The score moved from 263 to 264 (217 symbolic) on 390
decisions including four definition assumptions. Strictly finite
receivers stayed at 22 of 898. The remaining gap to the relaxed 472
is 208. Next compare external inputs (431 ceiling) with binding (384).

### External calls (round 6)

Run product_external.rb with the same four tuples as product_origins.rb.
Keep original edges for all other exits and gate obligations. Resolve
direct calls by expression position, and retry external roots through
the complete chain. Require stable dispatch before accepting a pinned
library method. A paid terminal return variable is transferable but
does not permit dispatch. A proposed generated reader bound must be
paid through its external leaf and must cover every return, including
nil where applicable. No scored proof used that proposed bound.

Of 166 rows, 123 chains stopped at the root (118) or first send (5).
Of 43 direct rows, 40 lacked a verified call result and one lacked
a reachable expression. Two gained conditional proofs. One requires
a slot and dispatch review plus a signature, the other an external
return decision. Withdrawing any of those payments breaks the
corresponding proof. The score is 266 of 1235 on 393 decisions,
including 219 symbolic results. The relaxed ceiling was 431.
The next two relaxed bounds are 386 for argument binding and 368
for parameters lacking visible callers. Both require input coverage.

### Product argument binding (round 7)

Run product_binding.rb with the same input tuples as product_external.rb.
Reconstruct positional, trailing and keyword arguments, expanding
literal array and hash splats. Evaluate supplied arguments at the
call site and omitted defaults in the callee. Require a stable
destination and a charged coverage review for all inputs. Never use
a default alone in the absence of callers. An aggregate rest, keyword
rest or block parameter cannot inherit an element type.

The 118 rows split by first barrier into 66 unverified destinations,
19 aggregate parameters, 17 without callers, 10 indirect routes and
six unknown values. Excluding calls to other verified class methods
left three rows with no caller. No proof was complete. The score
stayed at 266, 120 below the relaxed ceiling. The next candidate
is framework-supplied inputs for the separate 100 no-visible-call
rows (ceiling 368). A registered callback can also have ordinary
callers, and a registration alone cannot rule out replacement.

### Reviewed capacity and Ruby call expressions (round 8)

Run product_expression.rb with the same four input tuples as
product_binding.rb. The previous 368 estimate for 100 callerless
inputs omitted 90 distinct entry reviews. Retain those fees even if
every supplied value is known. In the relaxed graph 372 targets
have a proof. For each target intersect all its minimal supports.
Their union has 508 mandatory payments against 389 available after
reserving four for fixed definitions. Omitting a target saves at
most the size of its intersection. Even summing the largest sizes
requires omitting at least 23 targets to save 119 payments. The
resulting ceiling of 349 (+83) is below the selection threshold.
The relaxed replay reached 346. These hypothetical inputs receive
no credit. The entry proposal was set aside before implementation.

Of the two remaining options, call expressions had the larger bound
(443 versus 424 for path-sensitive reevaluation). Preserve nil on
safe navigation, use assignment values on normal completion, and
require a proven block-independent return or a complete app return
proof. Reject escaping blocks. All 174 targets were aligned. Of these
144 still required call evidence, 15 lacked a supported scope and
14 had no reachable value in the slice. One new string result
required both existing reviews. One other target was displaced,
leaving 266 on 389 payments including four app assumptions, with
218 symbolic results. Replaying the previous payments also gave
266. The remaining 155 expression-flow targets now have a relaxed
ceiling of 425. Path splitting must retain every reachable store.

### Branch-sensitive evaluation (round 9)

Run product_paths.rb with the four product_expression.rb tuples.
Preflight exit coverage, then enumerate conditional, case and
short-circuit arms. Cache truth only for an unchanged value in the
same replay. A new write or another unknown expression does not
inherit that fact. A truthy local excludes exact nil and false on
that path. Union the proofs for every reachable arm. Reject the
whole family on overflow (128 paths), never a prefix sample.

The 155 remaining expression targets required 316 replays across
98 supported bodies, 58 of which split. The first barriers included
59 unresolved calls, 32 unknown inputs and 28 unsupported scopes.
No additional complete proofs emerged. The score stayed at 266.
For the next comparison, grant ideal results but retain at least
one fresh review per affected target for a dispatch-based approach
or per method for an entry-based approach. The mandatory-payment
bounds are 461 across 476 candidate rows and 434 across 218 rows,
respectively. These are ceilings, with no credit for hypothetical
answers. A matching method name alone cannot establish dispatch.

### Reverse dispatch lookup (round 10)

Run product_reverse.rb with the four product_paths.rb tuples.
Index loaded definitions by the final message and require proof of
the receiver before using any candidate. Check known subclasses,
including inherited singleton dispatch. Match app body location and
argument shape or a pinned return contract. Preserve intermediate
path fees and require a review per new direct occurrence. Reject
escaping blocks and unresolved alternatives. A review alone never
supplies the return type.

Seven of 476 candidates gained links. Each requires a charged app
return variable and a dispatch review. Removing either loses the
proof. All seven fall outside the earlier 898 receiver cohort.
The new selection displaced one target, reaching 272 on 390 decisions
with 224 symbolic results. The gap to the optimistic 461 is 189.
Of 469 remaining candidates, 383 lacked receiver evidence and 37
lacked a usable contract. The next untried direction is checking
inherited entry contracts with full caller coverage (218 rows,
170 method charges, ceiling 438). An override need not accept
exactly the same inputs as its parent.

### Inherited inputs and generic exits (round 11)

Run product_generic.rb with the same four input tuples as
product_reverse.rb. Looking for an inherited parameter needs an
actual ancestor definition. Check every recorded host of each
module. Only 57 of 218 targets have such a definition. Even giving
all 57 a free answer leaves a ceiling of 331, a gain of at most 59.
The earlier estimate of 438 overlooked missing parent definitions.
The 249 blocked chains alone, retaining their path fees, were also
below threshold (355). Neither relaxation enters the scored graph.

Evaluate whole return bodies with class arguments preserved during
lookup and substituted in pinned signatures. Check every normal exit
and retain the original review fees. A type variable bound by a
method cannot inherit a same-named class argument. Honor the RBS
implicitly-returns-nil annotation per overload. For example, a
no-argument read of the first array element may return nil even when
the written return type is the element variable alone.

Of 360 candidates, 340 still had an unresolved call, 16 an
unsupported scope, two a yield, one self and one a hash. No new
complete proof emerged (272 on 390 decisions, ceiling 438).
The next two bounds use the product diagnostic only to locate
blocked targets. A named dependency (432 targets, ceiling 467)
can be unrelated to the actual returned value. A checker-rejected
argument (217 targets, ceiling 431) can have additional callers.
A diagnostic on its own establishes neither link.

### Tracing named product diagnostics (round 12)

Run product_diagnostics.rb with the product_generic.rb tuples.
A diagnostic locates an expression. Resolve its file, line and
lexical owner in the fixed source, then trace the actual receiver
and result path. Reject ambiguity, recheck all exits or stores,
and retain review charges. Product library results are separate
conditional leaves outside the frozen population, used only after
matching a pinned definition. Do not install the diagnostic itself
as a type. A pinned external terminal can instead use the existing
one-decision-per-universal-return-contract rule, with a separate
review at each use.

Of 432 named rows, 348 were located on a value path. There were
342 unresolved calls, 56 without a unique trace, 24 unsupported
scopes and seven other failures. Three gained edges, of which two
were replayable. Each of those required a different new external
contract and a dispatch review. Neither payment can be withdrawn.
One other result was displaced, leaving 273 on 390 payments, 225
symbolic. No product library leaf contributed to the score. The
gap to the optimistic ceiling of 467 is 194. Next compare complete
actual argument reconstruction (217 rows, ceiling 431) against
field write reconstruction (141 rows, ceiling 363), retaining at
least one coverage charge per method or field respectively.

### Recovering actual arguments (round 13)

Run product_actuals.rb with the same six paths per app as
product_diagnostics.rb. Require a unique call at the diagnostic
position, then bind every potential caller, including omitted defaults.
Review coverage once per method and retain prior gates and nested
dispatch costs. Auxiliary files can veto a proof. Inside a block
reject implicit self, shadowed bindings and unstable captures.

Of 217 targets, 178 had a unique anchor. Of those, 60 stopped on
block context or captures, 31 on unresolved calls, 25 on receivers,
19 on scope, 16 on auxiliary sites, 12 on destinations and 12 on
other barriers. Three linked but still depended on one absent and
two excluded inputs. No witness changed. The ceiling of 431 assumed
all inputs available, leaving a gap of 158 to the achieved 273.
ProductCapacity.next_bounds gives a dispatch relaxation of 461
(469 rows, one review per target), versus field recovery at 363.
Next test generated product RBS contracts across dispatch chains.
Require a matching definition and applicable signature. Reopened
owners and incompatible overloads can invalidate a name-only match.

### Product-generated RBS at dispatch (round 14)

Run product_generated.rb with the same input tuples. Index generated
RBS by absolute owner, method side and name. Check a unique declaration,
pinned gem source, exact shape and literal positional types. Reject
open overloads, annotations, blocks, keyword arguments, unusable types
and unresolved receiver alternatives. Product contracts are separate
evidence nodes outside the denominator. Preserve A, RBS and product
dependencies, pre-existing path gates and reviews of nested sends.

Across 469 targets, 261 attempts reached the generated lookup, 209
found declarations, 143 matched pinned sources and 36 passed the
contract check. Attempts include intermediate calls and repeats.
None discharged a complete target. The last barriers were receiver
364, contract 56, scope 20, syntax 11, lookup 9, missing definition 8
and one unmatched path. The relaxed ceiling of 461 assumed even
unknown receivers were resolved. The score remains 273 (gap 188).
Next compare conservative unions of incoming arguments (216 targets,
169 coverage fees, ceiling 436) with field recovery (363). Missing
indirect callers would invalidate an argument union. Including extra
same-name callers can widen a sound result.

### Conservative argument unions (round 15)

Run product_union.rb with the product_generated.rb inputs. Require
at least one indexed call reaching the target definition. Include
additional same-name inputs even for uncertain receiver identities.
Reject the entire transfer for unsupported inputs or indirect routes.
The method coverage review must still establish that no callers were
missed, including implicit or dynamically supplied arguments. Charge
nested producer checks separately. No membership or coverage claim
follows just from a matching name.

Of 216 blocked inputs, 36 lacked even a candidate call. Relaxing
the other 180 with one review per method gives a ceiling of 411.
An initial result of 285 was rejected: an unrelated singleton method
could be the only source for an instance method parameter. Requiring
a verified destination excluded 19 of 21 provisional transfers.
The two remaining parameters replace two slot decisions with two
coverage reviews, one producer check and a return decision. Both
downstream fields stay reachable. Total 275 on 392 decisions, 225
symbolic, gap 136. One new parameter has a concrete nominal bound,
the other still depends on a paid return. Neither proves a finite
set of receiver classes in the earlier cohort.

Rounds 13–15 gained two. Change direction from resolving more sends
to evaluating composite Ruby values as a whole. ProductOpportunities
relaxation of expression_flow plus unknown_value followed by
ProductCapacity.report gives 189 rows and ceiling 469, assuming every
blocked expression were resolved for free. Escapes and mutations
can invalidate inferred shapes. A state-only alternative (complex
stores, locals and memoization) has 90 rows and ceiling 368, below
threshold. Ignoring writes through an alias would be unsound.

### Composite values (round 16)

Run product_shapes.rb with the product_union.rb arguments. Trace all
normal exits, writes and actual parameters, including branch alternatives
and literal defaults. For fresh arrays and hashes recursively union
element types or keys and values separately. Keep evidence from product
parameters and verified nested calls, including each dispatch fee.
Reject unknown components, empty constructors, splats, nonlocal storage
and aliases with multiple reads. The aggregate type describes a fresh
value at transfer. Never assume later mutations preserve its shape.

The 189 targets comprised 83 parameters, 74 results and 32 fields.
No additional complete proof survived. The score stayed at 275 on
392 decisions, 194 short of the relaxed ceiling. First barriers included
64 unresolved calls, 35 unsupported scopes, 25 captures and eight
possible escapes. A fresh typed container in isolation does not solve
the upstream problem of determining the values it contains.

For the next trial, require at least one coverage check per output.
Relax all blockers on outputs of bodies containing a block or yield
(177 rows, ceiling 391), or an instance field read (171 rows, ceiling
383). These are overlapping sets. A syntactic occurrence need not
affect the value. The block trial ranks first. Require a verified
yield contract and preserve empty iteration, break and nonlocal exits.
A field trial would need to account for initialization order and aliases.

### Block-dependent results (round 17)

Run product_blocks.rb with the same inputs as product_shapes.rb.
Match the receiver and pinned definition before using a block contract.
Substitute the receiver's class arguments. If the result depends on
a method variable, bind it only when the entire block return type is
that variable. Require all applicable overloads. Preserve optional
results on empty iteration. An application method can instead forward
a known input to yield if its normal exits are covered. Reject unknown
arguments, unsupported captures and nonlocal exits. Keep the review
of the outer call and separate reviews for nested result producers.

All 177 targets remained blocked. First barriers included 61 receiver
failures, 40 other calls and 34 unsupported scopes. Six block forms
failed the control check and five lacked a usable signature. No new
proof was added. Total 275 on 392 decisions, 116 below the optimistic
391. A signature cannot supply the identity of an unknown receiver.

Next compare outputs of bodies containing instance variable reads
(171 targets, ceiling 383) and super calls (12 targets, ceiling 285).
Use the same one-review-per-output relaxation. Field initialization
order and aliases can invalidate read types. A super call can reach
a different ancestor when the receiver is a subclass.

### Instance field reads (round 18)

Run product_fields.rb with the same tuples as product_blocks.rb.
Find the classes that can host each method and include the ancestor
storage locations of every such class. Retain all store premises, A
and one coverage review per output. Do not use missing slots or a
known dynamic writer as corroboration. A directly preceding plain
assignment can replace the incoming value only without an intervening
call, branch or deferred execution. Otherwise include pre-write nil.

Of 171 outputs, 95 stopped before the field lookup. Last observed
stages for the other 76 were 5 read checks, 5 immediately preceding
assignments, 47 host family lookups and 19 typed receiver sets.
These are intermediate stages. No complete proof emerged. Across all
171 targets, 121 stopped on unresolved calls. The 392-decision total
stayed at 275, a gap of 108 to the relaxed ceiling.

Rounds 16–18 gained zero. Move from evaluating individual expressions
to specializing calls by execution context. Among unresolved dispatch
expressions, 259 contain an implicit or explicit self send (ceiling
431). Resolve the host class through the whole chain, including mixins
and subclasses. A block can change self. The alternative is specializing
callee bodies for actual arguments (245 expressions containing a name
also defined in the app, ceiling 425). A matching name alone cannot
justify substitution. Both screens allow one review per affected output.

### Host-specific self chains (round 19)

Run product_hosts.rb with the product_fields.rb arguments. Keep the
same host through implicit and explicit self sends, including mixins
and singleton ancestry. Require all indexed hosts, matching body
locations and compatible arguments. Reject delayed definitions,
block rebinding, unsupported control flow, reflection and cycles.
On a nested call prefer an established receiver proof. Otherwise
follow the app body in that host context. Keep all path fees and
charge additional inner sends. A pinned external terminal can be
priced as in round 12. Its paid variable is never a receiver class.
Coverage of the runtime hosts remains conditional on the review.

Of 259 candidates, nine gained complete paths. The last recorded
checks included 107 missing contracts, 53 excluded sends or contexts
and 30 failed lookups. Without paid terminal contracts the total
remained 275. With them, eight entered and five left the witness,
all symbolic. Total 278 on 392 decisions, 228 symbolic and 50 without
type variables. Gap to the optimistic 431 is 153. Removing each of
the eight proofs' payments separately broke all 22 replays. Five of
the additions overlap the older 898-row cohort. A nominal receiver
bound still leaves the concrete classes open.

Next compare specializing actuals for calls with a name in the app
index (239 targets, ceiling 423) with constant-receiver calls (123,
ceiling 356). Method and constant identity must be verified before
either substitution. The first screen only locates potential calls.

### Per-call argument substitution

Run product_inline.rb with the product_hosts.rb arguments. Match the
dispatched application body by position and bind arguments in the
caller. Only evaluate an actual when a reachable exit reads it. Keep
both arms unless the condition has a single known truth value. Stop
on recursion or an uncertain binding.

Of 239 name matches, 34 reached a body and none reached substitution.
The last checks included 63 dynamic barriers, 46 unknowns and 43
missing contracts. No proofs changed (278 on 392 decisions, 145 below
423). Next compare pinned gem bodies (447 name matches, ceiling 465)
with local receivers (204 targets, ceiling 401). Require the exact
implementation for the former and exclude ambiguous writes for the
latter. Neither screen supplies evidence for a type.

### Pinned Ruby implementations (round 21)

Run product_gem_bodies.rb with the product_inline.rb arguments. Prefer
the existing contract. For an unhandled send require a pinned file and
a unique lexical declaration at the runtime line with matching owner,
side and name. Bind the actuals and evaluate all normal exits. Separate
nested review positions by method. Reject unresolved constants and
fields in gem scope. This reads source without loading it.

Of 447 potential matches, 115 reached the pin check and 48 matched a
declaration. Their last barriers were expression 37, dynamic 3, gem
scope 3, method scope 2, contract 2 and lookup 1. No proof changed.
The 465 screen overstates the result by 187. In rounds 19 through
21 the total rose from 275 to 278, with 50 non-symbolic results
throughout. Stop expanding dispatched bodies.

Compare recovering parameter bounds from typed consumers (355 blocked
inputs, optimistic 484) and output bounds from typed storage or return
destinations (559 blocked outputs, 467). These broad screens replace
each blocked row by an ideal result with one review. They do not
establish that any such destination exists. A consumer cannot bound
a source if a path can discard, replace or narrow it first. Storage
also requires identity of the object and coverage of every write.

### Backwards through total input transfers (round 22)

Run product_consumers.rb with the product_gem_bodies.rb arguments.
Track copies of an input before any possibly interrupting effect.
Require a product bound on every arm, via a direct result, a field
write or an actual argument with verified binding on every receiver.
Keep the receiver proof separate from the value. Charge one entry
coverage review per input plus a review for each call occurrence,
retaining existing gates. An untyped alternative defeats the transfer.
This rule assumes the product bound covers all values at its location,
including writes and exceptional invocations for a parameter.

None of 355 blocked inputs passed. The first obstacles included 85
predicates outside the effect-free subset, 50 unresolved receivers,
45 unsupported assignments and 37 other effects. This is a limit of
the prefix proof. It says nothing about whether the predicate actually
raises. Total 278 on 392 decisions, gap 206 to the optimistic 484.
Next try typed consumers of results and fields (559 rows, ceiling 467).
A single use cannot stand for every call. A narrower store-only
approach (130 rows, 360) falls below the 100 additional target cutoff.

### Output coverage (round 23)

Pass the product_consumers.rb inputs to product_uses.rb. For a result,
require every candidate call to bind to the source definition and
deliver its value to a typed consumer. Charge each reviewed dispatch.
For a field, inspect writes across the host ancestry, reject generated
writers and dynamic stores, and include nil before the first store.
A write returning directly from a method inherits the product result
bound. The additional review covers completeness of calls or stores.
A read alone never establishes a field invariant.

Of 559 blocked outputs, one field qualified. Its sole assignment was
also the method result. Removing the coverage review lost that proof.
The first stops included scope (136), receiver (85), discard (67),
transformation (62) and indirect use (62). Total 279 on 393 decisions,
228 symbolic, 188 below the 467 screen. No prior proof was lost.

Next compare tracking expression values across local copies to typed
destinations (392 stopped rows, optimistic 467) with tracing unresolved
call results (244, 424). These screens assume a complete transfer with
one review. Overwriting an alias or omitting a control path invalidates
a transfer. A repeated call need not produce the same value.

### Copies after a producer (round 24)

Run product_copies.rb with the product_uses.rb arguments. After a
local assignment, follow the remaining statements, including the
continuation of the enclosing branch. Copy names independently, kill
only the overwritten name and require a typed destination on both
arms. Reject possible interruptions before consumption. Keep the
coverage and individual dispatch reviews.

Of 392 stopped expressions, four reached a local continuation. Two
stopped at another assignment and two at a predicate. No proof
changed (279 on 393 decisions, gap 188 to 467). Rounds 22 through
24 gained one non-symbolic field (278 to 279).

Switch from tracing uses to a union across possible implementations
of a send (459 rows, optimistic 465 with one review per row). Missing
implementations, dynamic dispatch and unbounded external receivers
must remain unknown. Compare with entry reconstruction (214 rows,
437 with 167 method coverage reviews), which can miss hidden callers.

### Union across implementations (round 25)

Run product_consensus.rb with the product_copies.rb inputs. Include
hosts of nominal module bounds and evaluate each implementation in
the appropriate caller frame. Union application result dependencies
and pinned contracts. Keep every occurrence charge. A missing method,
late definition or unknown receiver arm defeats coverage. Record
the largest number of distinct entries actually encountered at one
call separately from the number sharing its name. Failed searches
can stop early, so this is not a count of all runtime possibilities.

Among 459 targets, 392 encountered a name with multiple entries.
169 reached one verified entry at most and 290 reached none. No
multi-entry family completed. Last checks included 123 contract gaps,
98 unknowns and 88 dynamic cases. Unchanged 279 on 393 decisions,
186 below the optimistic 465. Compare reconstructing input tuples
across indirect entry routes (214 targets, 167 coverage fees, upper
437) with retrying only the 244 call-result rows (upper 424).
Registration may transform arguments. A call name by itself cannot
prove coverage. Next test the former, retaining producer fees.

### Indirect entry tuples (round 26)

Run product_routes.rb with the product_consensus.rb arguments.
Check literal send primitives on each receiver and normalize bound
Method calls only at immediate invocation. Verify explicit super at
the next definition across descendant chains. Bare super additionally
requires unchanged positional parameters. Retain existing coverage
and producer prices, and charge each forwarding step. Reject escaped
methods, unsupported registrations and job argument transformations.

The 437 ceiling covered 214 inputs, including 191 without an indirect
lead. The 23 remaining leads comprised 16 mentions, three registrations,
three job entries and one inherited call. A potential computed message
blocked 20, job transformations two and a hash producer one. Treating
all 23 as free would still allow only 317 reachable rows before budget
constraints (298 in a separate one-review-per-input relaxation).
The original estimate was too broad. Total 279 on 393 payments, gap
158 to the original screen and at most 38 to the revision. No new
type. Next compare reconstructing call chains from verified intermediate
results (244 rows, ceiling 424) with direct sends (215, 408). A result
from a different receiver or overload cannot replace the prefix.

### Verified receiver prefixes (round 27)

Run product_prefix.rb with the product_routes.rb arguments. Check
each original receiver occurrence, including the reaching definition
of a local. Keep existing path gates and price extra sends. Use
intermediate container classes for dispatch only. Substitute the
actual class parameters separately for each instantiation, preserving
nil and rejecting unresolved overloads or type variables.

Among 244 rows, ten resolved at least one nested send. Nine had one
distinct resolved position and one had two. The last stops for these
ten were lookup (3), expression (3), contract (2), field (1) and
dynamic dispatch (1). The witness remained 279 on 393 decisions,
145 below 424. Across rounds 25 through 27 there was no gain.

Change the source of evidence. For each product inventory count
entries outside model.slots passing ProductBaseline.category as
product. The four counts were 551, 1230, 65 and 251. None of these
2097 IDs was a graph key. They are candidate premises only. Keep
the target set fixed. Compare attaching extra product returns to
blocked sends (459 rows, optimistic 465) with attaching extra product
inputs to entry routes (214, 437). Names may refer to unrelated
definitions, and a formal bound does not prove complete coverage.

### Product evidence outside the target inventory (round 28)

Run product_outside.rb with the product_prefix.rb arguments. Keep the
same targets and prices. Use separate product premise IDs, matching
the runtime owner, side, name, source position and argument binding.
Read auxiliary declarations from the fixed source without execution.
Reject computed declarations, ambiguous owners and unmatched view
contexts. Only use a reader with a verified declaration and standard
implementation. Premises carry product and fixed-definition assumptions.

Of 2097 eligible outside rows, 209 were inputs or fields. Of the 1888
returns, 1687 were synthetic view owners. There were 45 verified bodies
and 14 readers. No invocation was verified on the 459 blocked rows.
The witness remained 279 on 393 decisions. The initial 465 ceiling
assumed every send could benefit. Even a same-name screen found just
40 rows (ceiling 310), including 23 with a verified name (298) and
three with a view name (282). Name coincidence is not type evidence.

Next compare inferring method type parameters from actual arguments
(366 rows containing arguments, optimistic 464) with recovering local
receivers (204, 402). Require every contributing argument and overload.
A missing input can widen a return. A local can be overwritten.

### RBS method variables from actual arguments (round 29)

Run product_method_types.rb with the product_outside.rb inputs.
Select every compatible signature by call shape. Match required,
optional, trailing, rest and keyword parameters. Combine the bounds
from every occurrence of a returned method variable, including
matching nested container arguments. Keep implicit nil. Reject
unknown contributors, unsupported conversions and bounded variables.
A receiver type parameter cannot be supplied by a same-named method
parameter. Price nested sends separately.

Of 366 potential sites, 35 reached dispatch with arguments and one
matched a signature family returning a method variable. It also had
alternatives involving conversions and an instance return. The full
union was unknown. No proof changed (279 on 393 payments, gap 185
to 464). Next compare local receivers under type guards (204 rows,
optimistic 402) with field reads (171 rows, 385). A guard must
dominate the use, test the same value and retain every other path.
A field may have been changed by an intervening call.

Round 30. ProductGuards follows positive local tests through branches
and exits, pricing the test and checking the primitive implementation.
Of 204 targets, four had a dominating test. One lacked a verified class
constant and three lacked the incoming type needed to exclude overrides.
No narrowing or new proof (279 on 393 payments, 123 below 402).

### Round 31. Replay conditional types through the product

Start with round 30 and run ReplayCoverage.scan on every app source
under app/ before restrict. Constant.new was covered, but an implicit
or self.new in a class method can supply another argument. One missed
factory invalidated the coverage premise for a parameter and its field.
Neither is a concrete seed now. Remeasuring gives 278, including 229
symbolic answers, and revises the optimistic named ceiling from 471
to 470 (421 targets). This correction is independent of replay.

Use ReplayDelta.inputs on each app's local proof map. In separate
disposable copies of the original pinned test workspace, move the old
.sigfactory/results.json aside to original.json outside the project
(otherwise settle can return immediately). Keep the facts and the same
checker. Inside the isolated bundle run product_replay.rb INPUT SEEN
with the product on the load path, once with an empty JSON object and
once with the concrete map. Only the writer's inputs are overlaid.
The seen file records attempted substitutions and differing spellings
or duplicates across rounds, not semantic errors. Never install the
result. ReplayDelta.audit expects triples of original project, control
directory and intervention directory, each copy containing app/, input,
original.json and seen. All four controls reproduced the frozen ledger.

49 injected, 1182 unchanged untyped, one excluded partial type, one
interface and two nominal/boolean candidates among the 1235. Of the 421
named rows, 418 stayed untyped, one was partial and two changed.
Intervention can also lose types: 127 interface slots became untyped
in one app. Never merge entire ledgers. Repeat on a fresh copy with
only the two corresponding formal inputs. This changed just the same
two outputs on the fixed population and no other row. ReplayReturns
requires a concrete argument proof without a purchased type, records
its product dependencies and prices every send. ReplayDispatch uses
the frozen table with the late-name veto and stable product declarations
across original, broad and focused runs. Eleven of fourteen sends passed,
three charged. Withdrawing each charge loses its result. This is still
conditional on product inference and the existing coverage premises.

279 -> 278 -> 279 (two gains, two losses vs round 30). 393 payments
including four fixed-definition premises. 31 base, 248 further, 228
symbolic, none unconditional. No confirmed erroneous new type. The
optimistic gap of 191 is not a count of checker errors. Next test
upstream markers, keeping expression counts separate from target slots.

### Round 32. Do high-volume unknown expressions reach slots?

Use the unchanged round 31 control and the fixed checker document
(check with calls and results on app Ruby files). MarkerExperiment.score
matches untyped calls to one pinned gem definition, including gem-defined
accessors, or to a target formal. It counts parameter reads and calls via
receiver chains or a unique preceding local write, within one definition.
This is a ranking proxy, not a proof. It misses ambiguous positions,
overloads and unknowns without an editable generated declaration. One
source is one declaration per application. Break ties by app and slot.

MarkerExperiment.plans selects 50 across all apps (39 library results,
11 parameters, 1109 ranked expressions). Repeat the fresh isolated
round 31 run with marker_writer.rb PLAN SEEN instead of product_replay.rb.
The plan maps generated relative filenames to slot/marker pairs. Use
both, library only and parameter only. Reuse the control for an empty
arm and the joint run for identical plans. Markers are arbitrary
nominal classes in the disposable RBS only. Never install or ship them.
MarkerAudit.audit compares the arms, excluding the same 11 injection
sites throughout. MarkerExperiment.reach compares unambiguous calls
in the control and joint checker documents by path, span and name.

All 50 markers were offered and 42 appeared in 607 of 9409 comparable
previously untyped call expressions. These include direct uses. Among
1235 slots: 11 inputs, 22 library-only downstream changes, 7 parameter-
only, zero shared or joint, one interface, one excluded partial type and
1193 untyped. 25 of 29 downstream types explicitly contain a marker.
Even the other four are experimental. Outside the target, 56 void rows
became typed, and five typed and eight interface rows became untyped.
The intervention changes checker behavior. It is not a sound upper bound.

Residual reasons: 289 call results, 261 actual arguments, 174 first
unknowns, 107 receivers, 64 body values, 59 possible callers, 51 widened
mutable arrays, 35 written values, 58 unclassified and 95 other named
stops. The 29 outcomes miss the 50-slot continuation threshold. No
marker is evidence, so 279 remains unchanged. With the original ledger
and one review per relaxed blocked row, actual arguments (218, optimistic
415) lead call results (202, 403) and first unknowns (110, 350).
Next inspect the actual-argument refusal, preserving every unmatched
caller and every unknown branch. Choosing one overload prematurely
or treating the first reported unknown as the only cause would be unsafe.

### Round 33. Follow every argument in a product refusal

Start with the unmodified round 31 ledger (no markers). In each clean
test copy move the cached results aside. Run argument_trace.rb TRACE
in the pinned bundle with the product on the load path. It records the
sure and possible calls given to Parameters.types and returns the exact
original answer. Require the same inventory on the entire fixed population.
ArgumentReplay.read consumes the pinned project, the round 32 control
checker document, the definition table and late names. Supply the original
slot reasons and the trace to apply. Only the last matching refusal is used.
Reject generated class-side proxies to instance methods and do not treat a
module as a known class for self. Each dispatch without a matching table
entry costs a review, as does coverage of a method's input set. Existing
gates remain. Loose calls must contribute too unless a different exact
destination is verified. Unresolved producers and shadowed or mutable
captures stop the proof. A trace establishes no types by itself.

On 218 blocked parameters, 13 linked (3/5/3/2), 8 still required a choice
of the target or had no support, 5 had independent supports. The 205
others stopped at producer 61, block 54, position 33, proxy or destination
14, no sure anchor 12, unknown leaf 12, flow 11 and other 8. Three new
targets entered the witness and two left. Withdrawing each charge for
the three new proofs invalidated that proof in all nine checks. None
entered the old 898 cohort. No confirmed new wrong type. One new result
is concrete and two remain conditional variables.

The 393 limit is a budget. Actual charges were 392 in rounds 31 and 32
(218 reviews, 54 external, 116 slots, 4 A), not 393 spent. Now 390
(220, 54, 112, 4). 279 to 280, 135 below the optimistic 415. 31 base,
249 more, 228 symbolic, none unconditional. Product only 16, A only 31,
product and A 16, product and A and RBS 2, A and RBS 2, other 213.

Rounds 31-33 gained one. Change direction from intervening on the same
checker to comparing independent analyses. Under one review per blocked
row, checking 431 method exits with the other bundled checker has a
relaxed ceiling of 465. Reconstructing storage invariants for 140 fields
has 368. A checker may discard an unknown branch, and a field can be
written outside the indexed paths. Choose the former and keep the ledger
fixed. Agreement on incomplete inputs is not a proof.

### Independent exit reconstruction (round 34)

Run steep_exits.rb with an output prefix in each disposable frozen project
with the Steep backend selected and boot disabled. Keep both documents
private. CheckedExits#index also needs the original Scarp call document,
generated declarations and model facts. Apply to the round 33 models with
the exact and ordinary documents in that order. Neither document supplies
a seed. A non-null generated reader still relies on its product declaration
even when both checkers agree. Definition identity relies on A and numeric
comparison relies on the pinned core contract.

Of 431 blocked returns, 15 had a usable exact answer and 18 an ordinary one.
14 agreed. Six lacked receiver evidence, five used unsupported blocks and
two lacked a complete exit slice. One survived, including independent checks
of the argument class against the signature. Granting all 14 free rows for
capacity only gives 296 (314 possible less 18 mandatory omissions), versus
the earlier 465 estimate for all 431 with a review each. Replay reaches 281
with 390 charges, 53 concrete and 228 conditional on symbolic types.

### Terminal stores (round 35)

StoreBounds indexes the app and lib source trees and checks each write
against the active method location in the frozen definition table.
A final plain assignment or memoizing assignment at method top level
returns the stored value whenever it writes normally. Reuse the entire
return bound for that write only. Include nil before initialization,
preserve prior gates and charge one storage coverage review per field.
This review must exclude writes from outside the index, including
reflective and framework writers. A fixes definitions, not storage.
Never infer the return from the field in the same step. Replay requires
a paid or independently established source and rejects unsupported cycles.

On 140 previously blocked fields, 47 hit dynamic operations, 5 named
writers, 9 uncertain scopes, 2 missing owners, 4 complex stores and 66
unresolved right sides (first failure only). Seven complete bounds cost
seven return decisions and seven reviews. All 14 withdrawals broke the
corresponding proof. Seven in, four out, 281 to 284 at 391 charges.
All seven are symbolic. No new concrete type. With one review per
hypothetical replacement, remaining parameter rows (363) have a relaxed
ceiling of 488 and method returns (430) 466.

### Paid bounds for total transfers (round 36)

Run TransferBounds with the original combined syntax tree, definition
locations and late-name veto on the round 35 models. Include blocked
upstream rows even if they have no direct stop. A reviewed input has to
reach its unchanged destination on every path. Entry coverage includes
absence of interventions such as a frozen receiver preventing a store.
Preserve dispatch costs. A dormant cycle alone contributes no bound.

Six of 363 inputs reached their field. Each was already paid and supplied
that field. Swap each separately for its field decision and entry review.
All six swaps cost one extra and gained zero. Standard replay is unchanged
at 284 on 391 charges. Of the other 357, the first blockers include 87
predicates, 50 receivers and 48 assignments. The 488 relaxation ignored
the dependency in the opposite direction.

Rounds 34 to 36 added four. Reversing existing transfers often spends
another review to exchange endpoints. Compare a forward proof independent
of unknown values on 430 returns (735 if all are free) with framework
entry contracts for 357 inputs (482 at one review per input). Both are
broad relaxations. An ignored normal exit invalidates the former, an
unobserved caller the latter.

### Normal results with unknown inputs (round 37)

Build NormalResults with the fixed definition table and late-name veto,
index the source root and FixedContracts for its locked bundle, then
apply to the round 36 models. Point KEYSTONE_GIT_CACHE at the existing
read-only checkouts to verify git-pinned sources by revision and bytes.
No app evaluation is required.

The bound covers normal completions. Conditions and ignored parameters
can be unknown. Scan explicit returns even in discarded expressions,
include rescue arms and implicit nil, follow reaching local writes and
recurse into matched bodies without assuming a type for their arguments.
For a short-circuit conjunction, only false and nil can escape from its
left operand. A disjunction cannot discard unknown truthy values.
Keep product dependencies, definition stability, closed host coverage
and fixed core signatures explicit. Unknown aliases, recursion limits
and incomplete evidence prevent acceptance. Failure categories record
the first obstruction in traversal order, not disjoint root causes.

None of the 430 blocked returns passed. The previous 735 relaxation
assumed all would pass for free. The 284-result witness was byte-identical
on all four apps. First stops include 121 unknown inputs, 64 unmatched
definitions and 51 unresolved constants. Granting all 121 outcomes for
free yields a ceiling of 416. Compare framework entry contracts on the
remaining 357 parameters (482 under one review per input). A framework
caller alone cannot establish complete coverage.

### Framework input bounds (round 38)

FrameworkInputs indexes app, lib and config Ruby sources. For each
host search active methods in the definition table. Verify source
against the lock and git pins before matching implicit and explicit
self sends to the target. Only literals, simple defaults and the
validated host itself can supply a bound. Direct application sends or
a reference by name veto a framework-only bound. A separate coverage
review must rule out other callers, including registration, dynamically
generated entries and external sites. An unreadable active source
cannot supply evidence. This search is incomplete for proxy dispatch.

For constructors, check Class#new and the active factory declaration.
A block may rebind self. An unresolved indirect constructor with compatible
arity vetoes the whole bound, including a keyword splat when the receiving
method may take a positional hash. This invalidated the only tentative
gain. Of 357 inputs, 271 lacked a matched framework site, 37 lacked a
host, 19 had aggregate bindings, 16 hit indirect constructors, 7 had
ambiguous constants, 3 lacked a constructor site, one lacked scope and
three remaining candidates had unknown actuals. Across the four apps
194, 229, 233 and 212 pinned source files were parsed respectively.
Final replay matched all 284 prior results (482 optimistic).

Next compare the 121 blocked returns with unusable inputs from round
37 (free ceiling 416), 159 blocked call results (382 at one review)
and 107 parameter shapes (355 at one review). Projecting away unknown
union members or erasing element types could invalidate the first.

### Whole-slot transfers at normal exits (round 39)

Run OpaqueResults with the same inputs as NormalResults on round 38
models. The 121 input stops split into 64 untyped, 43 interface, three
product, three excluded, three absent and five outside the inventory.
No void inputs. The 416 estimate was too high for composite product
types. Relaxing only the three product cases yields 292, and even
including all 64 untyped inputs for free gives 360.

Combine both sources of value identity under one rule. A complete slot
can flow to the result even when its class cannot be used for lookup.
Include the 159 stopped call results (free ceiling 453). After overlap
there are 189 candidates with a free ceiling of 485. This is a different
relaxation from one review per call. Preserve gates and require payment
or a separate proof for every term. A normal memoizing assignment returns
either a previous truthy value or the value just stored. Both are bounded
by a field contract covering all stored values. A nonlocal return bypasses
that argument and needs a separate term. Never infer a receiver class
from a symbolic term.

Twelve new symbolic proofs (eleven memoizing assignments and a conditional
call), five displaced, 284 to 291. Each of twelve individual withdrawals
removed its result. 392 charges including A. The resulting graph has a
297 ceiling, 326 even if every review gate were free. These ceilings
are for the current equations and do not bound other methods of inference.

### Demand for individual components (round 40)

Use ComponentResults with the round 39 models and NormalResults inputs.
The free research trial follows literal arrays and hashes through an
unescaped local heap, nested reads and direct destructuring. References
share updates. Stop on an unknown write key, an escape or eager default
with effects. Verify primitive lookup and keep ordinary key semantics
explicit. Also inspect a literal returned by a matched producer, or
passed to a matched single-expression reader. Specialization at one
call cannot type the reader globally. No cell is itself a type.

The initial syntax survey found 156 bodies with read calls. The final
screen also covers destructuring and literal arguments, with 246 distinct
targets (33, 101, 23, 89). There were 67 read attempts across the proofs
and zero selected components. First barriers include 27 unsupported
producer receivers and 17 producers without a literal tail. The synthetic
successes do not generalize to these apps. A free replacement of each
screened target gives 554. Actual replay is identical at 291 of 937.

For the next comparison replace all rows in each first-stop category
for free, before charging any actual dependencies. Shared result
contracts on calls including external constructors cover 286 candidates
(591 ceiling), recovering formal entry shapes 207 (512), and resolving
receivers and complex sends 193 (498). An apparent shared result may
vary with a block, overload or subclass. A formal may have an unseen
caller. Receiver resolution must retain each unknown alternative.

### Shared external returns (round 41)

Run SharedResults with the previous models, loaded table, late names
and pinned sources as in round 37. Screen the first stop for a call
result, external call or external constructor. A terminal application
of a pinned definition can reuse its existing external payment. The
agent must bound the entire definition across admissible inputs and
hosts. An individual observed return is insufficient. Block-dependent
calls, unverified locations and reflective sends supply no such proof.
Evaluate receivers independently. Never dispatch on the paid variable.

Also try introducing external payments in the same per-app namespace.
Require two distinct completed destinations for each new token, pruning
unsupported partners to stability. Entry and storage coverage incur
separate reviews and existing gates remain mandatory. In the first pass
existing tokens alone gave no proof. With independent receiver traversal
and new tokens, the only new candidate had a single destination.
The 286 rows covered 194 results, 61 fields and 31 parameters. First
stops included 66 unknown inputs, 46 storage failures and 41 unmatched
definitions. The free ceiling was 591. All 291 results and charges replayed
identically, including 51 external decisions.

Compare three free relaxations. Entry and binding failures (207, ceiling
512) need coverage even for hidden callers. Receiver and complex send
failures (193, 498) require all possible dispatches. Local binding,
unknown values, expressions and control flow (139, 444) require every
reaching assignment.

### Transport of argument lists (round 42)

Set up ForwardedInputs on the combined app tree with NominalCalls
locations and pinned contracts. Include ProductCallers auxiliary sites.
Inspect the 207 previously blocked parameters with a first stop of
parameter shape, argument shape or missing visible call. Require at
least one matched definition on every hop, and retain other possible
inputs. Preserve old gates and charge each wrapper for coverage. Follow
a sole transparent forwarding statement with Ruby ellipsis or paired
positional and keyword rest parameters back to the original argument
list. Rebind there, retaining the original expression context. Trace
unchanged named inputs independently. Reject mutated packets, unmatched
sites and cycles without independent evidence.

No extra derivations. The paid witness was identical at 291 (512 free
relaxation). First stops included 111 without a verified destination,
27 absent, 20 indirect, 19 aggregate, 11 dynamic and 10 unsupported
producers. Two attempts to trace named inputs reached a preceding
formal. Neither completed a proof. No full forwarding packet passed.

Rounds 40 through 42 gained zero. Change direction to product inference
under equivalent normal-exit representations (248 candidates, 553 free
ceiling), compared with constant resolution (229, 534) and block exits
(122, 426). These syntax screens overlap. Rewriting cannot drop an
early return, rescue or ensure. Constant resolution must avoid shadowing,
and block completion must account for nonlocal control.

### Alternative exit forms (round 43)

For each frozen app, pass the root and round 42 blocked target IDs
(excluding missing rows) to VerifiedForms.overlays. Keep the resulting
JSON private. In the isolated frozen bundle, with boot disabled, run
check_forms.rb INPUT PREFIX using Scarp and the original signatures.
Project#telling changes checker input in memory. No transformed app runs.
Call VerifiedForms#index as for NormalResults and compare the three
parsed outputs (control, explicit, joined) and the overlays before apply.
A changed checker answer only nominates a body. Proof uses the original
source and previous slot bounds.

Of 248 methods, 247 admitted explicit returns and 19 admitted a final
guard folded into a conditional expression. No new complete body answer
survived the ordinary result screen. Two previously incomplete bodies
had usable explicit return expressions across all exits. Require proof
of no fallthrough, count all returns and verify the individual terms.
The two checks agreed with isolated repeats. One stopped at an unresolved
constant. The other memoizes a value and the rescue only raises through
the unchanged Kernel implementation. A decision covering all stored
values bounds a normal return including the old truthy value. Remove
the decision and the derivation disappears. The checker's apparent
concrete result is never substituted for that storage decision.

291 to 292 on 393 charges (214 reviews, 51 external, 124 slots, four A).
53 concrete and 239 symbolic. The broad 553 screen assumed every method
with branching syntax could be filled. Next compare constant references
(228, ceiling 534), block exits (121, 425) and exception paths (33, 332).
Lexical shadowing, escaping blocks and replacing a pending return from
ensure can invalidate the respective transfers.

### 44. Resolve constant receivers under fixed definitions

Run ConstantResults#index on the frozen project and pinned contracts,
then apply to round 43. Keep the original 228 blocked returns containing
a constant in the combined source scan. Two lack a matching declaration
in the file index. Of 226 indexed, 140 never need a constant receiver
before another stop or an unrelated result. Of 86 reaching lookup, 15
fail constant identity and 71 resolve every attempted constant. Of those
71, 37 stop at method definition identity, eight at storage and six at
native contracts. Resolving a module does not establish the result of
sending a message to it.

Require the named class or module in the eager table, check lexical
nesting and ancestors, require direct qualified children, and reject
competing names, pending loads and syntactically named mutations in
app and lib. Absolute roots bypass lexical shadowing. Computed writes
remain an A exposure. No constant value inferred from a test or from
a class name alone. Existing late-method vetoes still apply.

292 to 292 on 393 charges. The optimistic 534 waived all remaining
obligations on these returns. No new proof, identical decisions and
provenance. Next use the fifth-round experiment to test whether exact
source coordinates can recover declarations hidden by lexical indexing
without accepting aliases or dynamic replacements.

### 45. Recover source bodies at verified coordinates

Fifth-round experiment. Run CoordinateResults instead of ConstantResults
on the same 228 returns. Index direct module_function copies and defs
in class_methods blocks as candidates. Reject duplicate same-line names.
Require active owner, side, original name, pinned path and start line
before following a body. A macro location alone cannot stand in for a
def. Late definitions remain unknown. No new shared signatures.

Of 37 stops after resolving a constant at the definition check, 36
pointed into gems and one into the app. Recovered five module copy
uses and one concern use. All six hit a further constant barrier
(five receiver lookups and one constant value). The other 31 still
lack a verified body. Even granting the 37 directly would leave
other proof obligations. 292 to 292, identical cost, types of evidence
and decisions. No new outputs. The broad screen ceiling remains 534.

Rounds 43–45 gained one. Switch from locating declarations to binding
values at each individual call, keeping actual arguments separate
across invocations. Broad screens over blocked returns with a call
taking arguments (375, ceiling 689), a block or yield (121, 425),
or a field read (75, 376) waive all obstacles on those rows. These
are optimistic overlapping counts. Avoid conflating splats, keywords
and defaults, missing block escapes or assuming fields are initialized.

### 46. Demand actual operands in the caller's environment

Run ArgumentResults on the frozen round 45 models with the same table,
late definitions and pins. Screen blocked returns with a CallNode carrying
arguments anywhere in the definition. Keep the original combined-source
screen even for definitions the individual files cannot verify.

Install a frame only when dispatching, after evaluating the receiver.
Use reaching definitions to distinguish parameter reads from subsequent
assignments. Demand the corresponding operand under the parent frame,
including when nested calls reuse the same parameter names. Check
positional, trailing and keyword bindings. Allow literal defaults.
Reject ambiguous expansion, dynamic keys, escaping blocks and complex
defaults. Whole-slot decisions remain symbolic and cannot drive lookup.

375 screened, broad ceiling 689. The first stops include 65 definition
checks, 50 opaque receivers, 50 unknown inputs, 37 storage checks and
29 host checks. Only one proof reached a demanded actual. It led to
a product interface, still outside the nominal seeds. The screen waived
every other obstacle on a row even if the call was incidental. No new
output. Decisions and provenance unchanged at 292 on 393 charges.

Next compare chained sends (343, ceiling 654), blocks (121, 425) and
field reads (75, 376). Recover intermediate receiver types only if
all alternatives support dispatch. A missing union arm, an escaping
block or a read before initialization can invalidate those transfers.

### 47. Use intermediate return types for chained sends

Compare ArgumentResults and ChainResults on the same blocked methods
containing a call whose receiver is a call. Record a method once when
at least one demanded intermediate call returns a nonempty set of
nominal receiver terms. Count before looking up the next selector.
Reject unknown arms and paid variables. Expand optional and union
members, and use container heads only to find dispatch targets. Keep
the product row as receiver evidence. For zero-argument native sends
require the pinned contract and active definition. Keep the final
type check separate from intermediate erasure.

343 screened, 159 reached intermediate lookup. Receiver terms in 5
control methods and 13 with the new mechanism (eight added, none lost).
These are partial paths. Six stop at a definition check, two at generated
methods, two at lookup and one each at constant, storage and native
checks. No new complete exit. Backbone would still need every write
through use, including paths from unobserved calls. 292 to 292, same
393 payments and provenance. The optimistic 654 waived all other stops.

Next compare implicit zero-argument sends (224, ceiling 530), block
exits (121, 425) and field reads (75, 376). For implicit sends test
whether generated readers can be verified across hosts. Reject changed
owners, escaping blocks and uninitialized storage respectively.

### 48. Implicit reader calls

Compare ChainResults and ImplicitResults on 224 blocked returns with
implicit zero-argument calls. Use load_readers with the original
product facts after indexing. Keep unsaved nil. Require active reader
identity on each host, a pinned generator and a single reflected
nonpolymorphic target for singular associations. Treat the reflection
contract as a conditional product premise. Reject opaque column slot
numbers. For Ruby accessors require the literal declaration at the
active line, the standard macro and the whole field bound.

104 reached implicit lookup. Six association and two ordinary reader
paths advanced. Two still had symbolic receivers, three stopped at
lookup and one each at generation, definition and forwarded super.
Intermediate nominal candidates on at least one path increased from
10 to 16 on this screen, without a complete write-to-use account.
Backbone remains paused. Costs, proofs and outcomes unchanged at 292
on 393 charges. The free 530 ceiling waived every obligation on a row.

Rounds 46–48 gained zero. Switch from receiver recovery to control
transfer. Compare blocks and yield (121, ceiling 425), array/hash
construction (96, 396) and field reads (75, 376). Block escapes can
replace normal results, aggregate writes can alias and reads can
precede initialization. Start with block exits.

### 49. Route block exits to the correct continuation

Compare ChainResults and BlockResults on the same 121 blocked returns
with a block or yield. Keep a lexical return in the enclosing method
summary even inside a second block. A break belongs to the block call,
a next to the yielding expression. Reject unsupported jump values,
ambiguous control flow and changed bindings. Verify the active Kernel
implementation before using tap or then. No runtime return samples.

66 reached a literal block send. The broad ceiling 425 waived all
other checks. First stops include 22 definitions, 14 unknown inputs
and 12 unsupported block forms. Intermediate receiver terms on at
least one path rose from two to three. No complete account of input
origins and all writes through uses for Backbone.

292 to 293, 392 charges (214 reviews, 51 external, 123 slots and four
A). The newly derived return had been paid. A nested early nil and
normal String result cover its exits under A and two pinned signatures.
Its caller keeps the existing review but loses the slot decision.
55 concrete and 238 symbolic, 33 base and 260 subsequent. A plus RBS
without product rises from two to four, other conditional from 209
to 208. No new unconditional results. Next use the fifth-round
experiment to combine normal exits with verified non-returning calls
across guard and rescue paths.

### 50. Separate abrupt paths, returned values and fallthrough

Fifth-round experiment. Run ExceptionResults on the 48 blocked method
returns containing a handler, ensure or a candidate nonlocal call.
Keep explicit returns apart from the tails of statements. A rescue
contributes possible results even if the protected body always raises.
An else consumes only ordinary fallthrough. An ensure with no normal
exit replaces the pending transfers. Require the active native Kernel
definition before dropping an exception arm. Reject retry and returns
hidden inside expressions the walker cannot decompose.

21 methods reached a verified Kernel transfer. The broad 348 ceiling
also waived independent stops such as six block forms, six embedded
returns and six missing definition matches. One memoized result gained
a symbolic bound shared with its field. Both the existing storage
review and external result decision are necessary. Removing either
loses the result. Treating Kernel raise as late in all four tables
also takes 294 back to 293.

293 to 294 on exactly the same 392 charges. 33 base and 261 subsequent,
55 concrete and 239 symbolic. A without product or RBS rises from 48
to 49, still conditional on the two decisions. No new signatures.
Next compare branch refinement (234, ceiling 540), assignment paths
(150, 457) and keyword calls (136, 443). Rebinding, alias writes or
hash conversion can respectively invalidate the evidence. Start with
branch-local facts and expire them when their subjects change.

### 51. Attach branch facts to individual reads

Run BranchResults on the 234 blocked returns containing if, unless,
case or a short-circuit expression. Index each guarded read by AST
identity. Continue a test past a guard only if its taken arm ends in
return. Discard facts across block boundaries, captured writes, later
assignments and writes outside the direct statement list. Validate
nil? on every known host and Module#=== on a case class. The false
edge of a bare local permits nil and false independently of its input.

Four demanded reads had a candidate condition. Two lost it at the
write check. The remaining two stopped on an unknown input and a
constant. The 540 ceiling waived all remaining problems on these
returns, including 48 definition and 31 input failures. No new proof.
294 on 392 payments with identical provenance.

Rounds 49–51 gained two. Switch from return paths to entry coverage.
Compare non-constructor parameters (331, ceiling 642), storage (133,
438) and initialization parameters (26, 329). Investigate whether
different callers can share a bound through verified entry routing
without silently dropping unobserved inputs. Aliasing threatens field
identity and overridden construction can bypass initialize.

### 52. Partition calls by active definition before joining operands

Use RoutedInputs with the combined source, auxiliary sites, frozen
definition table and product seeds. Include every blocked parameter
except instance initialize. For a same-name call exclude it only when
all receiver alternatives dispatch elsewhere. For mixed host sets keep
the argument. Require a definite witness, all bindings and a paid
coverage review. Keep old gates and charge nested producer reviews.
A missing host, unknown receiver, indirect reference or unbound
operand leaves the row unresolved.

331 parameters, 177 with multiple candidate sites. With literals and
forwarded parameters alone, 18 had at least one verified destination
with a represented operand. Following nested app method returns raised
this to 26, including 11 with multiple such sites. None had complete
coverage. These partial edges cannot establish finite inputs. First
stops include 110 receiver, 51 block context and 40 unobserved scope
failures. Broad ceiling 642, measured 294 to 294 on identical 392
charges, unchanged provenance and no new outputs.

Next compare field storage (133, ceiling 438), calls without indexed
scope (90, 393) and implicit block context (71, 373). Test whether
all stores can be bounded together without conflating same-name
fields. Missing owners or a rebound self can invalidate the latter
two transfers.

### 53. Partition stores by intersecting host families

Compare StoreBounds with FamilyStores on 133 blocked fields. Index
app and lib. An unknown splat at a direct standard writer declaration
after an array constant assignment blocks the entire declaring family,
regardless of the names. Do not extend that veto to disjoint families.
Unscoped dynamic writes still block the app. Require active definitions,
retain a storage coverage review, and include nil before the first write.
Evaluate the RHS for every shared host, retaining failures even if a
different store is resolved. A direct terminal store can instead use
its enclosing normal return bound.

42 fields encountered a disjoint same-name store. 22 had at least one
bounded store. Five gained conditional rows, each requiring a method
return decision and a storage review. None supplies a finite concrete
set, so there is no new write-to-use evidence sufficient for Backbone.
First failures include 27 unknown inputs, 24 definition checks and
12 unscoped dynamic cases. Broad ceiling 438. Identical decisions and
provenance at 294 on 392 charges.

Next compare unresolved receiver paths in incoming arguments (140,
ceiling 447), unindexed scope (90, 395) and block context (71, 375).
Follow receiver producers without discarding unknown arms. Missing
owners and rebinding remain risks for the other two alternatives.

### 54. Follow producers of incoming receivers

Run ReceiverInputs on the 140 round 52 parameters with at least one
receiver stop. Replay against round 53. Recover candidate hosts from
reaching assignments, standard construction, typed application returns,
pinned zero-argument native contracts and product fields plus nil.
Keep every alternative. Reject missing classes, opaque sources and
field reads in a potentially rebound block. Retain coverage and nested
producer reviews. A receiver premise never supplies the operand type.

31 parameters now have a finite set on at least one retried lookup,
including intermediate lookups. One complete conditional link. First
stops include 42 producers, 39 unknown sources and 12 unknown arms.
The new parameter shares a return decision under two nested reviews
and a coverage review. Removing any of the four loses the proof.
This does not provide the full provenance of unobserved writes and
uses required for Backbone.

294 to 294 against a broad 447 ceiling. One gained and one displaced.
392 charges (215 reviews, 50 external, 123 slots, four A). Product
plus A without RBS rises from 14 to 15. Other conditional drops from
208 to 207. 55 concrete and 239 symbolic.

Rounds 52–54 gained zero. Switch from joining upstream sources to
downstream expression values. Compare assignment expressions (150,
ceiling 459), keyword calls (136, 445) and aggregates (96, 400).
Prioritize distinguishing an assigned value from the result of the
writer. Avoid conflating the return of an explicit send with assignment,
keyword conversion with ordinary binding, or mutable aliases with
independent copies.

### 55. Values of assignment expressions

Run AssignmentResults on the original 150 returns with local writes,
instance writes or instance memoization. Those forms alone miss some
writer expressions. Report seven additional returns with attribute
or indexed writes separately. Keep the frozen universe and score.

Use Prism's attribute_write? to distinguish an assignment from a
direct method send. Include nil for safe navigation. For ||= retain
the old truthy reader result as well as the new operand. For &&=
allow nil and false on the skipped arm. These are conservative bounds.
Use the original argument and receiver nodes for getter lookup.
A terminal local directly witnessed by a field store can use its
whole storage bound if neither a later write nor capture can change it.

54 original returns demanded a reaching definition, 13 reached a
memo and five a direct assignment. Four needed conditional getter
lookup. First stops included 28 definitions and 19 unknown inputs.
In the seven additional rows three needed conditional getters and
none completed. No plain attribute assignment was demanded in either
group. 294 on the same 392 charges with identical proofs. The broad
ceilings are 459 on the original screen and 466 with the supplement.

Next compare keyword calls (136, ceiling 445) with arrays and hashes
(96, 400). Avoid treating positional hash conversion as a keyword
binding or assuming that mutable container contents stay unchanged.

### 56. Preserve keyword and positional hash binding

Run KeywordResults on 136 blocked returns containing a keyword hash.
Expand literal double splats, reject computed keys and duplicates,
and bind declared names before projecting a keyword rest. A positional
hash is separate. Only project an immediate, sole native Hash read
with no opportunity for earlier mutation. Verify default lookup for
a missing key. For pinned contracts keep every compatible keyword
overload and reject ambiguous positional conversion or untyped arms.

22 returns demanded a keyword send. Seven stopped at definition
identity, five at lookup, three at conditional index writes, two at
pins, two at recursion and one each at generated code, forwarding
super and capture. The optimistic 445 ceiling also removed obstacles
unrelated to keyword binding. No new complete proof. 294 to 294 on
the same 392 payments with unchanged provenance.

Compare index reads (137, ceiling 447), aggregates (96, 400) and
super (11, 313). Start with indexed values. Missing keys, mutable
aliases or an intervening ancestor can invalidate each respective
transfer.

### Round 57. Project typed containers at a read

IndexResults follows product slots through the call frame. Require
the native method on every indexed host under A, including nested
dig steps. Use the product invariant at the read, including tuple
positions and array bounds. A missing array element can yield nil.
Hash fetch can use its explicit fallback. A general Hash may have a
default proc, so ordinary lookup cannot assume nil. Reject slices,
unknown arms, dynamic keys and blocks. This relies on the supplied
container invariant surviving writes, never on a test observation.

Of 137 screened returns, 60 demanded the projection. Stops were
shape 27, definition 8, missing container seed 8, storage 6, unknown
input 6, generated code 3, flow 1 and array literal 1. The free
ceiling of 447 bypassed all these obligations. No proof added, 294
to 294, identical paid and derived rows including provenance.

Rounds 55–57 gained zero. Change direction from method exits to
recovering missing caller contexts. With the round 52 route tags
restricted to still blocked inputs, unobserved, indirect and context
cover 160 slots (free ceiling 468). Producer and operand recovery
covers 78 (381). Choose the former. A template or callback may run
under several hosts, and finding a caller does not prove coverage.
Keep all reviews. Operand recovery alone could miss a reaching write.

### Round 58. Recover entry context

ContextInputs distinguishes an anchor verified against the loaded
body from a possible extra caller. Retain the latter's actuals when
they are literal or lexical and independent of a rebound self. Require
a complete chain of ordinary primitive yields to restore block self.
Charge each such dispatch, each verified native forwarding site and
the existing coverage review. Unknown callback registration, binding
and operands still veto the whole parameter.

160 blocked inputs from the round 52 screen. At least one literal
was recovered for 24 inputs and a lexical operand for two. No complete
yield path or verified forwarding site. First stops included 73 context
values, 19 indirect routes and 17 producers. The optimistic ceiling
468 waived all outstanding obligations. No new row, 294 to 294 with
identical decisions and proof dependencies. Partial finite receiver
events for 25 inputs include four outside the earlier round 54 hits.
These are intermediate lookups, with no complete write-to-use paths.

Compare the union of still blocked input route tags in rounds 52,
54 and 58. Operand recovery (context value, flow, producer, unknown,
constant, binding or default) covers 216 with a free ceiling of 525.
Host recovery (unknown arm or source, missing host, constructor or
unresolved dispatch) covers 102 with 409. These overlap. Choose the
first, retaining every actual and default through binding. A missing
write or an omitted subclass can invalidate the respective approaches.

### Round 59. Bind operands in their own environment

OperandInputs evaluates actuals in the caller and defaults in the
definition. Keep all reaching assignments and all arms including
implicit nil. Reject captured writes, a default referring to a local,
a rebound self, or an unsupported source. Carry the full product,
field and fixed-definition evidence. A producer lookup and coverage
review each cost a decision. Known native contracts require a complete
bound across hosts.

216 blocked parameters in the round 58 operand screen. At least one
operand completed for 38. First stops include producer 40, scope 35,
unknown source 25 and flow 19. Only one entire parameter closed, by
following an omitted keyword through its default and a verified method
return to a paid field. This is a symbolic transfer dependent on two
product slots and A. Each of the three local payments was necessary
under individual withdrawal. No new RBS dependence. Intermediate
finite events for 28 inputs include two outside rounds 54 and 58.
There is still no complete provenance for unobserved writes and uses.

The optimistic ceiling 525 bypassed all other obligations. One field
left the witness when the new parameter entered. 294 to 294 with
392 to 391 payments including four A decisions. Product plus A only
rose from 15 to 16. No product, A or RBS dependence fell from 207
to 206, still conditional on other premises. No unconditional result.

Use round 60's open experiment for grounded recursive value transfers.
Try simultaneous propagation through cycles with an independent value
source. A cycle of receiver checks alone cannot supply a value.

### Round 60. Grounded recursion and simultaneous stores

GroundedCycles partitions all graph dependencies into strongly connected
components. For a homogeneous group of transfers, induct on earlier calls
for passed arguments or finite normal subtrees for returns. Summarize all
external values together, retaining reviews, receiver evidence and internal
requirements. An ungrounded component, a missing arm or a back edge through
lookup is insufficient. This replaces the group's rows and need not preserve
every possible paid cut for a multi-member group. The only homogeneous
group rewritten on the panel was a singleton.

A method ending in a field assignment and the assignment itself describe
one event. Initial nil does not bound the RHS. Revisit every overlapping
write with the terminal shortcut disabled and retain the storage review.
Of 18 components (34 nodes), six were reverse aliases, one had an out-of-
panel input and one was a recursive return. Ten store cycles: four failed
definition identity, two failed lookup, two lacked receiver evidence,
one encountered a block and one had an independent RHS. The fully relaxed
panel ceiling was 318. The resulting graph ceiling is 303.

294 to 295 on 391 payments. The new field transfers a paid return or nil,
conditional on a product receiver and A. Withdrawing either local fee
removes the result. The related method also acquired product dependence.
No new concrete type or RBS use. The recursive return alone did not enter
the witness. One more partial receiver was resolved, with no new complete
write-to-use account for ambiguous candidates.

Rounds 58–60 gained one. Switch from recovering incoming values to
constructing element and key/value types. Collection expressions and
builders screen 128 blocked returns (optimistic ceiling 434). Exceptional
control flow screens 46 (350). These are broad method screens. Mutation
after construction or a changed block result can break the first approach.
A rescue path or replacement exit in ensure can invalidate the second.

### Round 61. Build collection types from complete elements

CollectionResults checks fresh array and hash literals, including
nested values, and builds RBS type arguments from all possible arms.
Reject empty columns, spread operands, symbolic elements and reuse
of a fresh construction through mutable storage. Check each native
builder and the underlying each implementation for Enumerable.
Block exits can replace the whole result. Exclude unverified callbacks
on existing arrays, and never infer a column type from pluck by name.

On the four frozen apps, 128 blocked returns contained collection
syntax. 34 demanded a builder, five a hash and three an array
(overlapping screens). The first stops included 25 callbacks where
mutation could not be excluded, 19 definition mismatches, 14 missing
host sets and 11 storage barriers. None completed a construction.
The free ceiling 434 waived the whole method. The witness remained
295 on 391 decisions with byte-identical provenance.

Compare calls inside blocks (112, ceiling 421) with argument-bearing
calls on named classes or modules (143, 452). A callback can mutate
the receiver through an alias. A class method can return an unrelated
object or dispatch through a different singleton ancestor. Choose the
second and bind actuals to the verified implementation or contract.

### Round 62. Bind calls through singleton ancestors

FactoryResults checks the actual singleton lookup including extended
modules, inherited methods and coordinate-verified module copies.
Bind the caller's argument packet before using an application body.
For native and pinned gem signatures, use literal positional classes
and keyword names. Retain every compatible overload for an unknown
operand. An independently proved or paid return slot may carry the
whole bound after binding. It cannot serve as an unknown receiver.

143 blocked returns contained the syntax. 37 demanded the dispatch.
Adding the coordinate index increased successful argument bindings
from seven to 16 returns. Six reached Class#new. No complete result.
Among the 37, twelve stopped on constant resolution, seven on definition
identity, four on dynamic calls and three on missing signatures. The
free ceiling of 452 bypassed these obligations. The witness stayed at
295 with the same 391 payments and identical provenance.

Compare block calls (112, free ceiling 421) and qualified constant paths
(82, 389). Choose block effects. Aliases can mutate the iterated object,
and a nested constant can shadow a name from the enclosing module.

### Round 63. Check callback effects across method boundaries

EffectResults walks all statements, argument expressions and tests in
a collection callback, even those discarded by the result analysis.
Follow required positional arguments through verified application
definitions. Check native reader identity on every host. A captured
alias, unverified default, hidden conversion, nested write or recursion
vetoes the effect proof. Support one explicit argument, it or _1.
An initial pass with an unknown element only records obstacles. A
positive proof still requires the actual element set and a second
check for every host, as well as the original builder contract.

112 blocked returns contained a block with a call. 25 reached callback
checking. Eight stopped on parameter shape. Of the rest, eight lacked
input evidence, seven stopped on definition identity and two at native
code. No complete element set entered the host-specific pass. The free
ceiling 421 supplied entire returns. Replay remained byte-identical at
295 with 391 payments.

Rounds 61–63 added zero. Effects alone cannot recover the input. Switch
from separate passes to combining proofs in a single evaluation. Among
still blocked returns, 264 occurred in at least two of the round 49,
51, 55, 56, 57, 61 and 62 screens (free ceiling 578). A separate
alternative, narrowing on class, nil and presence predicates, covers
50 (355). Overlap alone is no proof. Composition must preserve every
gate and the same call frame. A redefined predicate can invalidate
narrowing. Choose composition.

### Round 64. Compose transfers in one evaluation

CombinedResults installs the original assignment, branch, index,
keyword and factory rules as shared modules on the collection and
block evaluator. They share lexical bindings, the call stack, host
checks and evidence. Keep the mutable-store veto even if assignment
analysis supplies the RHS directly. A failed specialization for a
collection name can retry ordinary dispatch without a block. Restore
the evidence sets before retrying. A successful proof requires at
least two distinct rule families. An attempted rule is not a proof.

Intersect the combined source index with blocked returns present in
two or more of the seven round 63 screens. Of 264 returns, 176 stopped
without a retained rule tag, 71 with one and 17 with two. Among the
17, five stopped on definition identity, four on constants, three on
storage, two on aliases and one each on forwarding, flow and capture.
45 returns tried ordinary dispatch after a failed specialization.
None completed it. The free ceiling 578 treated every screened return
as already proved. No new proof. Replay remained byte-identical at
295 on 391 payments.

Round 65 is an open experiment. Feed concrete derived bounds back
into receiver lookup, carrying the underlying evidence and charges.
The current witness has 55 concrete results and 240 symbolic ones.
A paid variable cannot dispatch. A later payment overriding a derived
slot must not erase the prerequisites that justified dispatch.

### Round 65. Reuse concrete results without dropping their fees

Correction to the earlier witness. A detached product type can contain
a method variable. A variable in an RBS method is scoped by its binder.
It does not identify a class at another call site. Require fully
qualified names in detached rows, including generic arguments, and
invalidate corresponding product edges in cached graphs. The fixed
signatures confirmed all six exclusions were variable-dependent.
Five were in the panel and one outside. Eligible product rows change
from 1809 to 1804 and exclusions from 154 to 159. The denominator
3934, untyped 1235, interfaces 383, void 323 and absent 30 are fixed.

Exactly one previous derivation transferred a free method variable.
On the identical 391 payments the corrected result is 294, down from
295. Recomputing at the existing cap gives 295 on 393 payments, including
217 reviews, 50 external bounds, 122 slots and four A charges. A symbolic
field replaces the invalid result. None of this change is a feedback gain.

FeedbackResults replays a witness, rejecting symbolic values, any
unknown union arm and proofs relying on value payments. For dispatch
only, propagate nominal heads under the entire original set of reviews,
product premises and assumptions. A later payment for the intermediate
slot cannot replace those obligations. Repeat until no new eligible
receiver is found. Tests withdraw the review and replace the slot.

54 concrete, 241 symbolic. Two concrete bounds had unsupported arms.
Of 52 usable receiver bounds, none was demanded before evaluation
stopped in the 415 blocked returns. Allowing all reviews during discovery
raised the pool to 59, still zero demanded. No new proof. The corrected
graph ceiling is 302. Compare local receivers (237, free ceiling 549)
and field receivers (54, 358). Next evaluate reaching definitions at
local receiver uses independently of exit traversal. Reject captured
writes. Field recovery would also require complete writer coverage.

### Round 66. Start at the local receiver read

LocalReceivers indexes the reads before summarizing any exit. Keep a
separate cache per method, keyed by AST identity. Require every host
and reaching assignment. For unsupported surrounding flow, allow a
stable parameter or a unique direct write preceding a later sibling,
excluding captured writes and reflective access. Treat the RHS call
as a receiver demand. Merge sources, contracts and assumptions only
when a result actually consumes that bound in the original frame.
The independent comparison uses the previous receiver evaluator on
the same reads, without the new cache.

237 blocked returns contain 950 local receiver calls. Finite nominal
bounds rose from 38 to 40 across the same sites. Two additional reads
in different methods have multiple alternatives including nil. No
unknown arm was removed. 18 methods had at least one finite bound,
but only six consumed one before another stop (four definition checks,
one capture, one storage). Of 910 unresolved reads, 269 lacked input,
167 had unknown writes and 137 lacked flow. The ideal ceiling 549
skipped whole methods. No new row. Replay stayed byte-identical at
295 on 393 payments. The two reads lack full write-to-use provenance
across the unobserved entry boundary.

Rounds 64–66 gained zero. The detached-variable correction also raised
the cost of the witness by two. Instead of requiring one receiver bound
across all invocations, compare specializing whole result paths on
caller argument packets (151 blocked returns with parameter-name reads,
free ceiling 459) with binding callback values (110 with block reads,
417). Choose the first. Unobserved calls need coverage review and
unknown operands remain unknown. The second risks rebinding or a
different yield arity. Both are broad screens, not predicted gains.

### Round 67. Keep each caller's arguments together

PacketResults binds actuals and omitted defaults before evaluating
the normal exits for each call and host. Keep mixed calls, require a
verified anchor, retain the coverage review and all dispatch gates.
Only a stable Boolean or nil formal with a determinate truth value
can prune an if or unless. An unresolved operand can use an existing
whole-parameter product premise. An unknown arm vetoes the join even
when other packets succeed. Record every attempted outcome.

Of 151 parameter-name screens, 54 reached packet evaluation. There
were 124 attempts, including 22 methods with multiple attempts. Only
one method had any complete attempts. Five of its 13 succeeded, six
lacked receiver bounds and two lacked a scope. One method pruned a
branch but still lacked a receiver. Across all screens 32 lacked an
anchor, 19 a host and 17 a source. The free ceiling of 459 skipped
these conditions. No new row. 295 on 393 decisions, identical replay.

Compare local and implicit reads inside blocks (110, free ceiling 417)
and destructuring or splats (22, 326). Choose the first. A yielded
argument must not be confused with an outer capture. Array conversion
and trailing positionals could change the second mapping.

### Product round 68 — Ruby block bindings

YieldBindings distinguishes values supplied by a yield from reads in the
enclosing method. It restores the caller frame for next and normal exits,
pads missing positional arguments with nil and rejects potentially unpacked
single arguments, mutation, reflection and unresolved captures. The lexical
read must contribute to the proof. No new free contract or decision class.

Across the four fixed snapshots 110 blocked results contained block reads.
42 reached block handling, one reached binding and that one lacked a
verified flow for its capture. The optimistic ceiling of 417 assumes all
110 free. The actual 295 (gap 122) reproduced every charge and witness
from round 67 including dependencies. No new types to check.

Next compare correlated branch exits (186, free ceiling 494, unsafe if
a predicate changes between tests) with eliminating irrelevant statement
prefixes (176, 486, unsafe if effects escape). Choose the former.

### Product round 69 — correlated exits

CorrelatedResults checks the unsplit exit slice, then reruns it under
both truth values of each repeated stable local predicate (up to six,
leaving further branches joined). Only non-reassigned locals or a single
leading initialization qualify. Calls, captures and mutable tests cannot
justify pruning. Path-specific reaching definitions expire on each exit.

The 186-site screen counted any if/unless/case, not repeated predicates.
Only one had a repeated stable test. It still required an unknown input.
166 stopped without a stable test, 18 without a host and one without a
definition. Thus the screen ceiling 494 overstated applicable scope:
295 unchanged, gap 199, identical decision and proof archive, no new types.
931 tests and 66,558 assertions passed.

Rounds 67–69: zero net gain. Stop selecting syntax by its presence.
Compare two changes of unit: grouping unresolved returned values by
shared upstream obligation (415 blocked returns, all-free ceiling 734)
versus checking complete call families (355 blocked parameters, 670).
Neither screen estimates actual reuse. Try the former in round 70.
Do not merge unrelated sends by spelling, or discard costs for dispatch,
inputs or context. Entry families would also need unseen callers covered.

### Product round 70 — shared provider bounds

Across all 415 blocked returns, join normal exits after dispatch and
charge a symbolic external bound per app and active owner, method side
and name. This assumes a decision covering all arguments and receivers.
Use only table-native entries or unique pinned gem bodies, never dispatch
on that bound, and retain prior gates. New bounds must serve at least two
different complete rows even after dropping other singleton proposals.

Rejected preliminary 296: a pair shared Kernel raise. A nonreturning
call cannot supply a value. Reusing ExceptionResults removed the pure
raise case and left only the normal provider for the mixed case.
Of 415, four complete proposals remained. Three were new singletons,
one reused an existing external key but no other selected output used
that key. Two fee withdrawals each invalidated the new symbolic result.
There was one displacement, no new concrete type or finite receiver.
Main stops included definition identity 92, unknown input 56, opaque
receiver 41 and storage 40. All-free ceiling 734, actual 295, gap 439.

393 charges (216 reviews, 51 external bounds, 121 slots, four A).
33 base and 262 propagated, 54 concrete and 241 symbolic. Product only
15, A only 49, both 18, all three 3, A and RBS 4, other conditional 206,
unconditional zero. 934 tests and 66,576 assertions passed.

Next compare grouping complete entry packets across parameters (355,
free ceiling 671) with sharing field write coverage (128, 434). Choose
entry packets. Unseen calls and positional or keyword mismatches must
remain obligations. Storage would require proving common writer sets.

### Product round 71 — shared entry packets

EntryPackets routes and binds each candidate call once per definition.
The existing fee already covered all its parameters. Keep that fee,
all prior gates, receiver evidence and per-operand charges. Include
constructors only with constant, ordinary new and initializer identity.
For dynamic expansions only project required positions before the first
expansion. An ambiguous site may widen a set but cannot establish that
the method is called. Never borrow a sibling parameter's value.

355 blocked parameters in 285 methods (226 singles, 49 pairs, nine
triples and one quartet). No complete new row. 110 had no verified
anchor: 80 with mixed candidates, 27 with none and three only elsewhere.
Other first stops included unknown source 46, producer 45, indirect 26.
Six parameters saw prefix fallback, all still blocked. Free ceiling
671 versus 295, gap 376. Identical replay including proof dependencies.

Next compare shared writer coverage for 128 fields (434 if free, unsafe
when a dynamic writer escapes the set) with recovering operand sources
for 123 parameters (429, unsafe if a union member is dropped). Choose
field coverage, retaining distinct value decisions.

### Product round 72 — shared writer definitions

WriterPackets indexes each encountered writer body once. The definition
check and parallel assignment layout can be reused. Keep separate field
coverage fees and independent RHS proofs, including nil. Only direct
array tuples without expansion or nested destructuring are projected.
A matching method set does not establish identical dynamic write access.

128 unresolved fields, 107 with at least one indexed writer attempted.
Of 123 distinct methods, 40 occurred for multiple fields. 49 fields in
18 groups had identical observed host/writer sets, before checking
completeness. One tuple projection, no complete new proof. First stops
included unknown input 28, definition 24, dynamic writing 12 and scope
10. Ceiling 434, gap 139, identical 295 replay. 938 tests passed.

Rounds 70–72: 295 to 295, with one swap. Sharing index work did not
reduce semantic obligations. Change direction. Compare proving that a
callee cannot complete normally across app boundaries (213 returns
and fields stopped at call results, all-free ceiling 522) with reconstructing
framework entry signatures (199 parameters, 510). Try the first.
These are broad screening ceilings. Preserve rescue and ensure paths,
reject unresolved dispatch, and never award a type to a bottom-only
exit. Framework contracts would require verified callback registration.

### Product round 73 — non-returning callees

AbruptCallees looks up an exact app definition under fixed definitions
and walks normal exits recursively for self sends. For explicit receivers
it can also remove a verified individual runtime host at dispatch.
A rescue result, ensure override, recursion without independent proof,
unverified definition or missing arm cannot establish non-return.
Only a complete empty set of both explicit and fallthrough exits is
evidence. No award for an empty method result or an empty field RHS.

Of 158 returns and 55 fields blocked on call results, 26 and nine
respectively reached at least one indexed callee candidate. None proved
non-return. First stops included definition identity (47 returns and
18 fields) and unknown input (28 and nine). Ceiling 522 assumed all
213 free. Gap 227, unchanged 295 with identical charges and proofs.

Next compare verified framework entry contracts (199 parameters with
shape or missing-call stops, 510 if free) with recovering nominal
receiver identities (125 sites, 432). Choose entry contracts. A callback
name alone cannot prove registration, signature or caller coverage.
Receiver identities would require preserving every unknown arm.

### Product round 74 — registered inputs

RegisteredInputs distinguishes direct callback symbols on the lexical
owner from action filters, unrelated symbols and computed names. Check
the active macro against a pinned Rails source and implementation owner,
the application signature and other calls. Zero-argument callbacks can
supply literal defaults. A rescue handler needs a direct exception class
with standard matching. Retain a paid entry coverage check. Also search
active inherited pinned callers. Do not infer job values from enqueuing.

199 parameters screened. 30 had matching text or symbols but none had
the supported direct registration on the owner. Nine job parameters
had wrapped execution and no verified transport (one visible enqueue).
Of the rest, 163 entered inherited caller analysis: 82 no site, 62
other calls, ten host failures, six aggregate parameters, three unknown
values. 27 outside the supported registration forms. No new proof,
same decisions and dependencies, 295 vs all-free ceiling 510 (gap 215).
941 tests passed. This does not rule out registrations through concerns
or runtime metaprogramming.

Round 75 is exploratory. Reverse the direction for parameters carried
inside fresh literal containers into product-typed sinks. Project an
element bound only if every path delivers that input unchanged, without
intervening exceptions, overwrites or escapes. Keep product provenance.

### Product round 75 — projecting product container bounds

ContainerConsumers tracks a formal through copies and fresh literal
containers, splitting on simple predicates. At a typed return, field or
formal it projects the element through every bound alternative. It keeps
the sink as product evidence, separate from the projected type. Retain
entry and call fees. Reject escaping prefixes, duplicate keys, splats,
unsupported projections and paths that discard the argument.

355 blocked parameters. 109 bodies contained an array or hash, not
necessarily containing the parameter. None proved total delivery into a
container sink. Across 355, 98 stopped on effects and 87 on predicates.
The broad all-free ceiling for 109 was 414, gap 119. Replay unchanged
at 295 including dependencies. 943 tests and 66,729 assertions passed.

Rounds 73–75 gained zero. Stop varying control-flow or inverse consumer
proofs. Compare a common forward dispatch pass using active generated
product signatures at intermediate receivers (125 receiver stops, free
ceiling 432) with reconstructing assignment order across slot boundaries
(110 binding, unknown-value or complex-store stops, 421). Choose dispatch.
Avoid hidden overrides and missing union arms. The second approach risks
missing writes through aliases. Neither ceiling predicts eligible sites.

### Product round 76 — generated intermediate receivers

GeneratedReceivers checks product signatures against active dispatch
and a pinned gem file, accepting matched scalar literals or zero arguments.
Keep product, A and generated RBS dependencies. Erase collection arguments
only on the receiver side, retaining the full premise on an evidence
edge. All hosts must resolve. Parameter routing keeps the source call
and coverage fees. No extra fee for the generated contract itself.

125 receiver stops (80 returns, 21 fields, 24 parameters). 54 reached
lookup, 27 found a declaration, 14 pinned it and four resolved a
signature. Comparing the same return/field pass with an empty and full
registry gave three versus seven finite intermediate call receivers,
keyed by app, target, caller definition, host and offset. All four new
ones were singletons. These are local subexpressions, not the historical
898-call cohort or complete origin paths for Backbone. Three stopped at
storage and one at a pin. Ceiling 432, gap 137. Same 295 and identical
witnesses. No new type accepted.

Next compare generated normal results across 213 return and field
call-result stops (free ceiling 522) with assignment order across 110
local-binding, unknown-value and complex-store stops (421). Choose
normal results. Never transfer an erased receiver class as a complete
result, or omit overloads. Assignment ordering must exclude alias writes.

### Product round 77 — generated result values

GeneratedValues separates the complete return contract from receiver
erasure. Match literal positional and keyword arguments, reject open
signatures and keep the complete union, including nested collection
arguments, as a product value dependency. A dispatch-only premise cannot
on its own establish the value. Retain field coverage and existing fees.

Of 213 call-result stops, 24 reached a result lookup, 22 found a
declaration and 15 reached a pinned gem. Among these 15, eight encountered
nonliteral arguments and eleven encountered only excluded overloads at
a call (four encountered both obstacles across calls). Zero complete
result signatures. Separately 22 targets used an intermediate signature,
then stopped on storage 12, lookup six, pin two, definition one and
generated implementation one. Ceiling 522, gap 227, identical 295
replay. 951 tests and 66,776 assertions passed.

Next compare matching nonliteral arguments to pinned contracts for
complex and external calls (134 returns and fields, 441 if free) with
assignment ordering (110, 421). Choose the former. A possible overload
cannot be removed on partial evidence. Unknown aliases block reordering.

### Product round 78 — nonliteral operands

OperandContracts evaluates actuals in the caller frame before selecting
a fixed or generated signature. Keep seed evidence and all compatible
overloads for every positional and keyword combination. Stop on an
unsupported alternative, unresolved slot or more than 128 combinations.
Only exact scalar results can flow through this rule.

Primary screen 134, free ceiling 441, gap 146. 12 reached nonliteral
operands, two assembled all arguments and neither matched completely.
Separate replay of the previous 213: 18 reached operands and three
assembled them, zero matches. Among the previous 15 pinned result
targets, eight reached nonliteral operands and one assembled them.
Combined replay preserved all primary outcomes (one extra writer cache
reuse event), all charges and all 295 proofs. 954 tests passed.

Rounds 76–78 gained zero. Signature lookup resolved intermediate calls
but did not complete outputs. Change direction. Compare aligning source
definitions with loaded owners across the 146 definition/host stops in
rounds 70 and 72 (453 if free) with restoring assignment order (110,
421). Choose identity recovery. Do not equate aliases or reopened
methods on spelling alone. Assignment ordering must exclude alias writes.

### Product round 79 — active body coordinates

146 prior identity stops (122 returns from round 70 and 24 fields
from round 72). Of 122 returns, 87 already matched the top-level
definition. The original stop could be deeper. Check the table owner,
side, original name, pinned file and unique line before attaching a
previously unindexed def. Reject ambiguous lines, unsupported lexical
constant references, super and late definitions. For a module without
an instance host, check each loaded singleton chain containing it.

One application body and four extension targets reached evaluation.
Four stopped on storage and one on unknown input. 26 lacked a concrete
host and 114 stopped on definition identity. 90 encountered at least
one source location without a def on that line. Do not treat a macro
invocation as the generated body. Ceiling 453, gap 158. Identical replay
including all 393 charges and 295 proofs.

Next compare the 90 macro-location screens (396 if free) with assignment
ordering (110, 421). Use the round 80 exploration allowance for the
smaller group because generated definitions recur across both returns
and writers. Try reconstructing the generator's value source from pinned
declarations and framework facts, rejecting coincidental line matches,
dynamic names and overrides. Assignment order remains sensitive to aliases.

### Product round 80 — value sources behind generated methods

On the 90 prior no-def locations, follow pinned query delegation through
all and the model relation, CurrentAttributes singleton delegation to
the instance, reflected singular reads, generated columns and native
attribute readers. Check active owners, pinned generator locations and
argument shapes. Collection associations, dynamic names and unresolved
overrides do not supply a value. Keep nil on reads and preserve the
source field or product fact. This is an exploratory screen.

11 targets reached a value source. Seven newly reached an intermediate
receiver resolution compared with the same targets in round 79.
This is a partial expression count, not complete provenance through
unseen calls and every write. Ten targets still stopped downstream:
lookup three, opaque receiver two and five other blockers. One new
symbolic field follows an initializer parameter through a reader.
All four individual charge withdrawals removed the new proof. One old
target displaced. Ceiling 396, gap 101, same 295 (54 concrete, 241
symbolic). 217 reviews, 51 external, 120 slots, four A. Product alone
15, A alone 50, both 18, both plus RBS three, A plus RBS four, other
conditional 205, unconditional zero. 960 tests passed.

Next choose assignment order (110, free ceiling 421) over mixed entry
routing (80, 385). Do not assume a write reached a read across an
unknown alias, or that a mixed call necessarily hits an entry.

### Round 81 — ordered expression transfers

OrderedSlice follows stores through argument lists, arrays and hashes, joins
skipped safe-navigation paths and drops field facts across intervening calls.
The four frozen apps exposed 110 blocked targets (17 returns, 17 fields and
76 parameters). Ordered locals reached 15 return and 29 parameter analyses,
and a direct field read reached one field analysis. Finite intermediate
receivers among the 76 stayed at 6. No new complete proof survived. The
393-charge witness is identical to round 80 (295, gap 126 to free ceiling 421).

Rounds 79–81 gained zero net locations. Pivot from expression order to
tracking initialization by allocation until escape (127 blocked fields,
free ceiling 433). Aliasing, partial initialization and calls before reads
can invalidate a store. Separating mixed caller inputs instead screens 80
parameters (ceiling 385), below threshold and unsafe if a caller is missed.

### Round 82 — allocation-local fields

AllocationFields interprets positional constructor inputs, locals and field
copies for direct fresh reads. It checks Class#new, initializer and reader
identity and rejects escaping or conditional constructors. Inside initialize
it can also forward definite stores up to an effect barrier. Storage review
and the global nil alternative remain mandatory for field bounds.

Of 127 blocked fields, 17 reached an initializer write. Seven stopped at
unknown inputs, three at scope, two at opaque receivers and five at other
unsupported expressions or flow. No direct fresh reader was reached and no
initializer transfer completed a proof. Unchanged witness 295 (138 below the
free ceiling 433). The field count overestimated applicability.

Next compare blocked call results (241, ceiling 551), receivers (124, 431)
and parameter shapes (106, 413). Pursue joint completion of call results
from previously separate partial proofs. Never splice proofs across different
invocations or drop a gate. Receiver narrowing can omit dynamic subclasses,
and shape matching can miss forwarded arguments.

### Round 83 — joint call evaluation

JointCalls composes ordered reaching definitions with active body lookup,
macro readers and operand contracts in the same frame for returns and
writes. Entry packets combine ordered argument reads and generated receiver
contracts, retaining all caller obligations. No cross-invocation stitching.

All 241 blocked call-result targets were visited (158 returns, 55 fields,
28 parameters). Ordered locals were consulted for 96 targets. Dispatch was
attempted for 131 return or field targets. Four of 19 nonliteral operand
cases reached complete argument sets. Leading stops were definition identity
49, unknown input 40 and opaque receiver 36. No witness changes (295 of
937, free ceiling 551). Next prioritize receiver candidates (124, ceiling
431) over parameter shapes (106, 413) and complex calls (96, 402).
Receiver alternatives must retain unknown branches and every dispatch
obligation. Parameter forwarding and block effects limit the other screens.

### Round 84 — alternative receiver heads

ReceiverArms projects conditionals, short circuit expressions and literal
containers only at dispatch. Unknown reachable arms abort the join.
The same 124 targets (80 returns, 20 fields, 24 arguments) ran through
JointCalls alone and with projection. Intermediate call resolution grew
from 14 to 16, finite input traces stayed at two. Both gains passed array
construction and stopped at native or unmatched contracts. Unchanged
393-charge witness (295, free ceiling 431). The one lost intermediate in
round 83 stopped earlier on an opaque operand, with no lost final proof.

Rounds 82–84 gained zero. More receiver precision alone leaves independent
contract and input obligations. For the next open experiment compare
projecting output-independent library contracts with supplying symbolic
inputs at missing boundaries. The former still needs overload and block
coverage. The latter must charge each distinct unknown and must never
dispatch on a symbolic type. Try the latter to address missing sources
across multiple kinds of targets.

### Round 85 — paid input boundaries (open experiment)

BoundaryInputs prices a fresh universal type bound for an otherwise unusable
formal or field. A field bound covers every write on every relevant host.
No product type is imported for these decisions. The variable cannot drive
dispatch or overload selection. Existing reviews, gates and nil arms remain.
The outside-inventory variant alone reached no targets. Including absent,
excluded and interface rows as independently charged inputs screened 541
blocked returns and fields. The selected nine inputs cover eight interface
parameters and one absent field. None is a target or a free product premise.

At 393 (212 reviews, 59 external, 117 target slots, four A), 295 → 298
(33 base, 265 further, 53 concrete, 245 symbolic). Eight gained and five
displaced. All nine outputs using these inputs, including one previously
reached through a different proof, require A and paid evidence, with no
product or RBS evidence. Each individual fee withdrawal breaks its proof.
One field decision reaches two outputs. No unconditional results. Dependency
counts (product, A, RBS): 000 204, 100 13, 010 59, 110 15, 011 4, 111 3.
The graph ceiling is 306. The gap of eight reflects constraints relaxed
by the bound, not eight known attainable proofs.

Next compare incomplete formal inputs (355, free ceiling 675), call
providers (158, 469) and storage (120, 429). Try separating missing
incoming arguments from verified callers. Keep entry reviews, and never
substitute a paid copy of the entire target for a derived parameter.
Provider identity and mutations through aliases constrain the other two.

### Round 86 — split incoming contributions

SplitInputs keeps a reviewed caller set and at least one definite site with
an independently represented actual. Every remaining unsupported site costs
a separate call confirmation and a distinct bound per unresolved formal at
that site. Sharing a call confirmation cannot share an argument type.
These are conditional requirements, not observed values.

Of 355 parameters, 204 had no definite site, 99 had no independently
bounded actual, 19 were aggregates and 33 acquired conditional proofs.
Minimum proof costs range from 4 to 428. Two exceed 389 available after A.
For faster replay remove paths longer than budget minus reserved A from
each model's requirements before selection. Full and pruned runs agree
at 298 (33 plus 265, 245 symbolic). The free ceiling 675 ignores the missing
anchors and fees. At 212 reviews, 60 external decisions, 117 slots and
four A, one new parameter displaced one other result. Eight proofs use
the split (A only plus paid evidence). All 53 single-fee withdrawals
invalidate their respective proofs. No new concrete result.

Next compare blocked call providers (158, ceiling 519), storage (120, 480)
and parameter shapes (103, 463). Prioritize provider contracts across
multiple callers, guarding against aliasing different bodies or mistaking
a single observed return for a universal bound. Storage requires complete
writer coverage and argument shapes must preserve forwarded inputs.

### Round 87 — shared implementation bounds

SharedProviders combines source identity recovery and ordered local reads
with universal provider bounds. A priced application return keeps its
original slot identity even with arguments. Verified pinned implementations
can share a decision across calls with blocks only if the bound covers all
normal returns and no nonlocal jump bypasses it. The decision is never a
receiver type. Synthetic tests exercise two callers, late changes and break.

158 blocked returns screened. Three reached application providers and one
reached a pinned provider. Other definition checks stopped the first three
and an unresolved field stopped the fourth. No complete new row. Identical
serialized graph, decisions and proof sets to round 86. At 393 charges the
score stays 298, 221 below the free screen ceiling 519.

Rounds 85–87 gained three, all net growth symbolic. Switch from pricing more
unknowns to deriving bounds from how writes are constructed. Compare
structural decomposition of field writes (120, free ceiling 480) with
argument-shape normalization (103, 463) and complex calls (96, 456).
Prioritize fields. Preserve every writer and reject implicit conversions
without evidence. The other directions risk losing forwarded keywords and
nonlocal block exits respectively.

### Round 88 — structural field writes

StructuredStores expands literal array splats in parallel assignments,
including discarded middle elements and missing trailing values. It checks
the active native freeze implementation before retaining element types
for a freshly built array or hash. Each column needs a complete bound.
Unknown coercions, mutable nested literals and empty columns stop the proof.
All existing writer checks, field reviews and the nil arm remain.

On 120 blocked fields, eight reached mutable construction. None reached a
verified frozen literal or a decomposable tuple. Definition identity (23)
and unknown inputs (21) were the largest final stops. The free ceiling
480 substantially overstated applicability. Graph and witness identical
to round 87 (298 after 393 charges).

Next choose parameter shapes (103, ceiling 463). Require invariant bindings
under forwarding, defaults and positional post arguments. Complex calls
(96, 456) and locals (57, 417) fall below threshold and would need checks
for block exits and captured writes respectively.

### Round 89 — invariant argument positions

StableColumns retains only identical argument origins over successful
expansion lengths through the number of fixed positional slots plus one.
Beyond that width an expansion can grow only the rest or exceed arity.
The scan caps enumeration at four expansions and 4096 combinations,
falling back to the old bounds. Explicit keyword suffixes after unknown
merges supersede earlier values. Unknown later keys invalidate that suffix.

Of 103 parameter-shape targets, 32 lacked a definite site and 19 were
aggregates. Three reached positional enumeration (two missing hosts, one
aggregate). Two reached a stable keyword suffix (one unknown source and
one aggregate). No complete proof. The graph and witness matched round
88: 298 with 393 charges, 165 below the free screen ceiling.

Next consider one expression analysis for complex calls, local bindings
and unknown values (169, ceiling 531). All possible normal value origins
must survive, including nil and skipped evaluation. Caller recovery (95,
455) and delegation (52, 411) are below threshold and risk unseen calls
and incorrect implementation identity respectively.

### Round 90 — truthiness at expression joins

TruthSlice partitions literal origins on branches and short circuits,
preserves both paths for unknown predicates and projects setter results
including skipped nil. Captured writes stay unknown. The adapters cover
return expressions, field writes and incoming actuals.

169 targets (102 returns, 10 fields, 57 parameters), 66 projection attempts
by target. Replacing TruthSlice.analyze with OrderedSlice.analyze in the
same adapters changed no terminal reason, finite input trace (3) or
intermediate resolution (8). No anchor 24, unknown input 17, block 17
and definition 15 led the stops. Graph and witness unchanged at 298
(free screen 531). Current graph ceiling 359.

Rounds 88–90 gained zero. Change the question from local value origins
to which library calls have a result independent of their callback.
Methods containing blocks screen 118 returns (479 free ceiling). Compare
implicit calls with arguments (114, 475) where module lookup may differ
across hosts. Prioritize block contracts, checking yielding, nonlocal exits
and omitted overloads before using a callback-independent result.

### Round 91 — callback-independent contracts

CallbackContracts checks pinned gem or native dispatch and all overloads
matching the call shape. The callback can return void, top or an unconstrained
method variable used only as the callback result. No such type becomes
a seed. The outer result must be closed and precise. Reject nonlocal
exits, unknown positional arguments and ambiguous overloads. Keep the
ordinary fixed-definition and RBS dependencies.

Of 118 blocked returns with blocks, 67 reached block evaluation and 15
reached library callbacks. Thirteen lacked a qualifying contract and two
had unsupported arguments. No new accepted signatures. The graph and
witness stayed identical (298, gap 181 to the free screen).

Next investigate singleton dispatch through constant receivers (188,
free ceiling 550) over implicit receivers with arguments (114, 475).
Constant rebinding and inherited singleton implementations require
separate checks. Implicit calls can change meaning across module hosts.

### Round 92 — singleton receiver paths

SingletonPaths resolves constant alternatives through branch and local
origins. For a zero-argument application super call it searches after the
verified defining owner, keeping the original singleton as self. Require
the indexed parent body and active table location to agree. Unknown
alternatives, rebinding and delayed overrides block the proof.

188 return targets, 81 reaching a constant send. The 24 reaching inherited
implementations stopped at definition identity (14), storage (6), native
calls (3) or capture (1). No recovered local alias or parent traversal
on the real cohort. Graph and witness unchanged (298, free ceiling 550).
Next prioritize implicit calls with arguments (114, ceiling 475) over
field reads (73, 433). Distinguish invocation hosts, argument evaluation
and changes of self inside blocks. A field read alone cannot establish
that all writers have been covered.

### Round 93 — implicit receiver frames

ImplicitFrames keeps dispatch on the execution host and reads arguments
in the caller's frame, including a transparent forwarding relay. It
rejects implicit sends inside potentially rebinding blocks and opaque
splat coercions. Of 114 screened returns, 35 reached an implicit call,
24 resolved a target and 10 encountered a keyword packet. No relay or
literal splat completed a new proof. Identical graph and witness, 298
against free ceiling 475.

Rounds 91–93 gained zero. Move from callee interpretation to the
existence and coverage of caller edges. Round 86 left 204 formal inputs
without a definite caller (free ceiling 566), versus 99 with callers
but no independently bounded actual (459). Among the former, 118 have
mixed sites and 27 have no sites. Investigate a separate paid dispatch
confirmation for an independently supported candidate while retaining
every possible contributor and the entry coverage fee. Never turn a
missing call into a value or assume a positive answer without evidence.

### Round 94 — verified block callers

EntryWitnesses checks each block enclosing an implicit call against all
receiver alternatives. A direct zero-argument yield in a located app body
or a pinned Kernel identity yield preserves lexical self. Explicitly
charge the enclosing sends, the confirmed site and caller coverage.
No assumed positive call for an unrelated same-name site. A single
unchanged block parameter may carry nil or the original receiver.

Of the 204 parameters lacking a definite caller in round 86, 51 reached
the lexical check. One recovered a definite destination. Its actual was
a different local, not the yielded parameter, and remained unknown.
Graph and witness unchanged (298, gap 268 to the free ceiling 566).
For the next open experiment investigate local assignments inside
blocks, keeping captures and later iterations distinct. Reject delayed
execution and cross-iteration reads without a dominating fresh write.

### Round 95 — iteration-local inputs (open experiment)

IterationInputs starts every read name unknown at block entry. It retains
literal leaves after dominating assignments and allows a send only under
a verified lexical witness. Captured writes and nested blocks stop the
local proof. Captured reads cannot become literal premises.

322 blocked formal targets screened. Eight reached block-local analysis.
The one destination confirmed in round 94 now has two complete paths:
five reviews and one slot, or six reviews and one external decision, in
addition to the common A reservation. Both use one product premise and
no RBS. All 13 individual withdrawals blocked the corresponding proof.
Possible targets rose 379 to 380. Ceiling 359 and the selected 298
remain unchanged. The new conditional row is outside the witness.

Next compare uncertain call routes (153, free ceiling 515) with targets
having a definite site (103, 463). Test whether complete actual values
can safely widen an anchored input even if destination resolution fails,
retaining review fees. Never drop an uncertain contributor or count it
as evidence of an actual call. The alternative needs complete producer
bounds, including paths missing from observed caller sets.

### Round 96 — actuals at uncertain destinations

UncertainActuals retains a candidate's argument even if dispatch fails to
resolve. A separate definite caller is mandatory. Each uncertain direct
call needs its own confirmation in addition to coverage. Unknown operands,
unbound arguments and indirect calls continue to block the proof.

153 targets, 28 with a definite caller and 22 reaching the widening rule.
Seven stopped at argument binding, five at indirect calls, four at
unknown sources, two at unknown leaves and four at other barriers.
No completed new proof. Graph and witness unchanged at 298 (217 below
the optimistic screen of 515).

Rounds 94–96 gained zero selected results and one conditional row.
Change from caller recovery to decomposing normal exits. Conditionals or
explicit returns screen 187 targets (free ceiling 549), versus 158 with
writes (520). Price only independent unresolved exit sources, never the
entire target. Require a separately proven normal alternative, include
implicit nil and preserve nonlocal and ensure semantics. Write-based
recovery instead needs alias and mutation coverage.

### Round 97 — independent return alternatives

Of 187 screened returns, 106 had multiple exits. Eight reached a
priced source on at least one exit. None completed all alternatives.
Across the screen, 42 stopped at non-call expressions, 17 at definitions,
16 at missing concrete hosts and 11 at opaque receivers. All receiver
alternatives need verified dispatch. Failed alternatives roll back
evidence. Graph and 393-charge witness identical to round 96 at 298,
251 below the free ceiling of 549. No new types to audit.

Next compare returns containing writes (158, free ceiling 520) with
instance reads (73, 433). Recover assignment values separately from
setter results, guarding against short circuits and re-evaluation.
Reads require complete writer coverage.

### Round 98 — charge the source of a store

158 unresolved returns contained writes. Fifteen reached a store
operand. Five stopped on unknown inputs, four on non-calls, two each
on opaque receivers and constants, and one on an unknown alternative.
One memoized result required both a decision covering the field across
all represented hosts (including prior contents) and a verified external
provider decision. Withdrawing either broke the proof. Keep the prior
truthy alternative; a setter return is never the assignment value.

One symbolic result replaced another at 298 (222 below the free screen
of 520). Charges: 211 reviews, 61 external, 115 slots and four A.
Product + A moved from 15 to 19, A alone from 67 to 63. Other groups
unchanged. No new concrete type or new finite set in the 898 cohort.
Graph capacity 359 to 360. All 994 tests passed.

Next compare local reads (284, free ceiling 649) with blocks (118,
480). Trace priced operands back through reaching local definitions,
keeping unknown incoming paths, captures and intervening writes.
Block recovery would separately require dispatch and yield coverage.

### Round 99 — sources reaching local reads

Of 284 blocked returns with local reads, 134 reached a read, 69
visited an operand, 15 encountered a join and 12 priced a provider.
Among the 134, 44 stopped on unknown inputs and 27 on opaque receivers.
No complete new row. All graph rows and the selected witness stayed
equal at 298, 351 below the optimistic screen of 649.

Rounds 97–99 added one conditional alternative and zero net results.
Pivot from recovering return values to verifying existing prerequisites.
For the round 100 free experiment, hypothetical removal of all dispatch
gates raises the graph ceiling from 360 to 379 vs 362 for storage
reviews. These are counterfactual bounds only. Reconstruct dispatch
evidence at original occurrences under fixed definitions. Never waive
a charge based on the row label alone. Missing provenance, ambiguous
receivers and late definitions retain the original fee. Storage would
instead require exhaustive writer and alias coverage. Neither alone
can bridge the gap to 937.

### Round 100 — verify existing tail dispatch (free experiment)

Match the original index-zero return, body location, self call and
provider identity for every indexed host. Preserve other gates and the
source decision. A shared review token may still be necessary elsewhere.
Of 1,679 gate occurrences, 73 verified, including 22 on previously
paid direct rows. 1,547 failed the shape check, 35 the tail check,
13 were singleton methods, nine lacked matching locations and two
failed control or caller checks. A still costs four decisions.

At 393 charges (207 reviews, 62 external, 120 slots, four A), 298 to
306, 33 base plus 273 additional. Eight added, none displaced. Seven
symbolic, one concrete String via a product return passed as an actual
with caller coverage and dispatch reviews. All 30 individual decision
withdrawals broke their respective new proofs. No incorrect type found.
23 selected proofs depend on this check. Of 306, 176 have other
conditions, 86 A alone, 15 product alone, 22 product and A, four A
and RBS, three all three. None unconditional. One newly selected in
the 898 cohort is symbolic, not a finite candidate set. Graph ceiling
360 to 363 vs 379 if every dispatch gate disappeared.

Next compare blocked parameters (321, free ceiling 688) with fields
(120, 484). Reconstruct inherited entry contracts by checking the
actual method table and forwarding signature, preserving unknown
external callers and argument changes. Field recovery needs complete
writer coverage. These population ceilings assume free resolution of
every screened site, not proof of contract availability.

### Round 101 — inherited argument packets

An ancestor signature does not bound every input to an override.
Follow actuals into the selected implementation instead. Check the
active caller and next ancestor for super, bind explicit arguments or
unaltered required positionals, and combine with ordinary same-name
sites. Retain the caller coverage fee and reject unknown alternatives.

Of 321 blocked parameters, 53 singleton targets were unsupported and
267 had no matching inheritance route. No matching super site. One
inherited self call had a second possible input with an unknown leaf.
No new row or incorrect type found. Graph and witness unchanged at
306, 382 below the optimistic 688. All 999 tests passed.

Next compare 120 blocked fields (free ceiling 484) with 118 returns
containing blocks (483). Try verifying the dispatch of writer methods
per concrete host before combining assigned values, retaining alias,
dynamic write and missing initialization barriers. The block alternative
needs complete yield and nonlocal control coverage.

### Round 102 — concrete writer dispatch

Check each overlapping writer against the host's first implementation.
A hidden writer can still execute through super or an alias, so fail
the field instead of discarding the write. Keep nil, storage review and
old gates. Only price a residual RHS call after identifying its body,
receiver set and provider. Unknown input values stay symbolic.

Of 120 blocked fields, 99 reached host checks, 77 attempted provider
lookup, nine priced at least one provider and two obtained complete
conditional rows. Seven encountered a hidden writer. Twelve stopped at
dynamic writes. Graph ceiling 363 to 364. One new symbolic field
displaced another result at 306, 178 below the optimistic 484. Its
product receiver, fixed definitions, storage review and external return
decision are required. Removing either charge broke the proof. No
new concrete type or incorrect result found. 392 charges (206 reviews,
63 external, 119 slots, four A). No single additional charge completes
a missing path for this selection. Product plus A 22 to 23, other
conditional 176 to 175. The new selection in the 898 cohort remains
symbolic. All 1,001 tests passed.

Rounds 100–102 gained eight results, all net growth from verifying
existing dispatch. Pivot to synthesizing block result contracts from
the flow of yields and normal exits (118 screened, free ceiling 484).
Require complete block escape and nonlocal control handling. Compare
exception and case path reconstruction (32, ceiling 397), which risks
dropping rescue alternatives and is below the size threshold.

### Round 103 — preserve the lexical block through forwarding

Carry the original block context across named block argument relays
while retaining each intermediate call frame for ordinary arguments.
Bind direct Proc calls only under verified native dispatch. Reject
block reassignment, escape, uncertain captures and nonlocal jumps.
Normal alternatives, including implicit nil, remain in the result.

118 screened returns, 45 reached a block call, nine forwarded to an
explicit receiver. Six stopped on definition identity, two on pinned
source lookup, and one reached Proc invocation but lacked a complete
capture proof. No new type or incorrect result found. Graph and
392-charge witness unchanged at 306, 178 below the free ceiling of
484. 1,002 tests passed.

Next compare hash and keyword expressions (151, free ceiling 518)
with blocks or array literals (144, 511). Project demanded keys
through binding and result expressions. Preserve unknown key overwrites,
keyword separation and mutation barriers. The alternative requires
proving callback isolation from mutable collection aliases.

### Round 104 — demand individual record keys

Follow literal string and symbol keys through fresh hashes, static
spreads, nested dig, keyword rest and positional argument binding.
Preserve last-write order and keep named keywords out of keyword rest.
A fetch default is evaluated even for a hit. Allow a nonliteral default
only for a direct fresh literal receiver. Reject unknown spreads and
unverified Hash dispatch.

Of 151 screened returns, 15 reached a keyed read. Six failed the
mutation guard, four the call shape, three receiver identity and two
arity. No new proof or incorrect type found. Graph and 392-charge
witness equal at 306, 212 below the optimistic 518. 1,003 tests passed.

Next free experiment: verify existing dispatch across multiple exit
paths. Removing all remaining method return dispatch gates in a
counterfactual graph gives a ceiling of 374 vs 368 for fields and 364
currently. The corresponding parameter bound is 362: the relaxation
can tighten after edge removal, so differences are not guaranteed gains.
Require exact occurrence identity and keep non-dispatch reviews.

### Round 105 — branch dispatch review (free experiment)

Require a matching occurrence count, return-flow membership, and
identical dispatch for every occurrence of the provider name under
every indexed host. For class methods use singleton ancestor chains.
Keep unrelated gates and the provider decision. Of 336 method dispatch
gates, 169 verified, including 19 in the previous selection. 53 had
nonmatching receivers, 30 lacked flow and 22 lacked matching tokens.
18 selected proofs now use the branch check.

306 to 313 with no lost results. 392 charges (201 reviews, 66 external,
121 slots, four A). No one-charge extension for this selection. Six new
symbolic results and one concrete product response on the nonrecursive
exits of a grounded retry. All 21 individual decision withdrawals broke
their new proofs. No incorrect type found. Two newly selected in the 898
cohort are symbolic. Of 313, 163 require other conditions, 100 A only,
15 product only, 28 product and A, four A and RBS, three all three.
None unconditional. Graph ceiling 364 to 367 vs optimistic 374.
1,005 tests passed.

Rounds 103–105 gained seven from verification. Pivot to creating new
paths by composing receiver alternatives across chained calls (341
screened returns, free ceiling 713). Preserve nil and unresolved arms,
and require dispatch on every host before merging provider decisions.
Recovering entries without a visible call (89, ceiling 457) risks
missing external callers and falls below the size threshold.

### Round 106 — compose per-host provider decisions

Checked 341 blocked returns containing chained calls. Permit previously
grounded nominal receivers with a graph evidence edge and intermediate
pinned signatures by argument shape. Keep all matching overloads. At
a terminal call, first try the normal proof for each host, then roll back
failed evidence before pricing that implementation. No symbolic provider
can become an intermediate receiver. Preserve nil on safe navigation.

163 targets attempted intermediate dispatch, 104 attempted signature
lookup and one used it. Twelve resolved an intermediate receiver.
Four reached terminal pricing; two stopped at provider identity and two
at lookup. No complete new proof or incorrect type found. All graph
rows and the selected 392-charge witness were unchanged at 313, 400
below the free screening ceiling of 713. 1,009 tests passed.

Next compare definition, generated method, pin and host barriers (125,
free ceiling 494) with input, storage and opaque receivers (113, 481).
Try recovering implementation identity from the loaded owner, original
name and pinned location. Never merge distinct alias bodies or assume
unreadable code. The alternative needs full write and caller coverage.

### Round 107 — recover original provider identity

Of 125 blocked chain returns, ten encountered an alias. Two matched
owner, side, original name and unique pinned or application body.
Both later stopped at constant resolution. Reject late definitions,
different locations, reflective name use and super. Nine targets used
a verified generated source. Of 39 targets with macro locations, ten
had explicit provider names in pinned declarations. A provider identity
can support a charged terminal result but cannot supply an intermediate
receiver type. All ten still lacked a definition proof.

No new type or incorrect result found. Graph and 392-charge witness
unchanged at 313, 181 below the optimistic 494. Next compare the 113
chains stopped by unknown inputs, storage or opaque receivers (free
ceiling 481) with 89 parameters without visible calls (457). Look for
concrete receiver unions supported by paid graph prerequisites. Keep
the full dependency path and reject symbolic values or circular proofs.
The smaller alternative risks missing external callers.

### Round 108 — receiver proofs conditional on reviews

Replay the existing graph with review tokens only. Carry the actual
review subset, assumptions and product dependencies into dispatch
evidence. A direct slot purchase must never bypass the review. Reject
unresolved cycles, symbolic receiver types and incomplete unions. For
dispatch alone retain the nominal bound of a class intersected with
interfaces. No interface alone supplies a class.

Of 113 blocked returns, 109 reached evidence lookup. Two in the 898
cohort had usable nominal receiver bounds, both requiring zero further
reviews. Both then stopped at definition identity. No paid review
unlocked a new concrete receiver. No new proof or incorrect type found.
Graph and 392-charge witness unchanged at 313, 168 below the optimistic
481. 1,013 tests passed. Complete provenance through every writer and
unobserved caller remains unavailable.

Rounds 106–108 gained zero. Pivot to instantiating pinned generic
return contracts from actual arguments (370 returns with non-block
argument calls, free ceiling 743) versus callback isolation for blocks
or arrays (144, 513). Reject unresolved overloads, type variables and
argument shape changes. Callback isolation risks untracked mutation.
These screens do not imply that every call has an applicable signature.

### Round 109 — method variables and symbolic operands

Share formal pairing with the concrete method type analysis. Carry
direct operand decisions through unbounded variables, unions and
optionals. Require every matching signature. Reject latent conversions,
unbound variables and ambiguous class substitutions. For immediate
dispatch only, a tuple or container can contribute its nominal class
when every overload supplies a known container head. Never publish
that erased class as a final result.

Of 370 screened returns, 48 reached argument signature lookup and
two matched generic results. Both supplied a receiver class only.
One stopped at native dispatch and one lacked a verified provider
on every host even with paid alternatives. One of these intermediates
is in the 898 cohort. No new complete path or incorrect type found.
Graph and 392-charge witness unchanged at 313, 430 below the free
ceiling of 743. 1,015 tests passed.

Round 110 free experiment: verify remaining return dispatch with
explicit receivers. Counterfactual ceilings after dropping remaining
dispatch gates by target kind are 374 for returns, 371 for fields and
368 for parameters. Require receiver identity across all alternatives,
preserve constructor and lexical constant checks, and keep separate
charges for external results.

### Round 110 — explicit constant receivers (free experiment)

Reuse the lexical constant resolver and reaching exit checks. Require
the active caller, stable constant identity, ordinary Class#new for a
fresh instance and exact provider identity. Keep all unrelated charges.
Of 167 remaining return dispatch gates, 33 verified, including 11 in
the previous selection. Two lexical scope and eleven other constant
failures retained their fees. Fourteen selected proofs use this check.

313 to 317 (35 base and 282 additional), four new symbolic results,
none displaced. All 13 individual charge withdrawals broke their new
proofs. No new concrete type or incorrect result found. Charges are
197 reviews, 69 external, 123 slots and four A. Of 317, 154 have other
conditions, 112 A alone, 14 product alone, 30 product and A, four A
and RBS, three all three. None unconditional. Two newly selected in
the 898 cohort remain symbolic. Ceiling 367 to 368 vs optimistic 374.

Next compare 232 blocked parameters without a no-visible-call stop
(free ceiling 603) with 118 fields (487). Use lexical constant and
construction evidence to distinguish actual callers, preserving unknown
alternatives and coverage fees. Fields need exhaustive writer coverage.

### Round 111 — constant and allocation identity at argument entry

Screen 232 blocked parameters excluding no-visible-call stops. Resolve lexical
constants and ordinary constructors directly or across all reaching local
origins. Require exact initializer identity, keep uncertain alternatives and
charge caller coverage. Across four snapshots 81 parameters encountered a
constant attempt, 77 had at least one successful lookup and 15 saw ordinary
allocation. These overlap and do not prove complete calls or actual values.
Among the 77, 15 stopped on producers and 10 lacked an anchor. No new proof.
The same 317 witnesses replay at 393 charges (35 base, 282 additional).
The free screen of 603 exceeds this by 286, graph ceiling still 368.

Rounds 109–111 gained four. Switch from caller identity to normal exits:
144 blocked returns containing blocks or arrays (free ceiling 514, beware
escaping control and mutation) versus 118 fields (487, incomplete writers).
These screens grant whole rows, not guaranteed gains.

### Round 112 — element-independent normal iteration exits

For native Array mapping, withhold the element even if the receiver type
describes it. A callback may alter the input via an alias. Reject reads
needed for output, check next values, join scalar breaks separately, and
reject nonlocal returns. Native predicate/count results need no element.
Require fixed dispatch including each for Enumerable filtering.

Of 144 blocked returns with arrays or blocks, 14 reached this transfer.
None established receiver and dispatch: six unknown inputs, four missing
definitions, two native stops, one constant and one mutation. Thus the
whole-row screen (514) overstates the applicable subset. Identical 317
witnesses at 393 charges, gap 197 to the screen, graph ceiling 368.
Next compare shared bounds on self sends (290 rows, screen 663; bound
all normal implementations including callback effects, not caller break)
with field coverage (118 rows, 487; all writes required).

### Round 113 — shared normal returns on self

Resolve implicit and explicit self sends on every host under A. Charge an
app return slot or an external implementation bound covering all arguments
and block results. A caller break bypasses this bound; join literal jumps
only at the call. Reject unknown jumps and unverified identities. New
external decisions must survive the repeated-use filter.

Of 290 blocked returns, 41 reached self lookup, seven encountered app slots
and seven pinned gem bodies. Five proposals failed the reuse filter.
Two app rows linked: a guarded block call with nil exits, and a field write
or either of two app calls. Both are symbolic; all four individual charge
withdrawals blocked their respective new witness. Neither is in the 898.
Two entered and one left at the budget, 317 to 318 (35 + 283, 55 concrete,
263 symbolic). Charges: 195 reviews, 68 external, 125 slots, four A.
Product only 14, A only 114, both 29, A plus RBS 4, all three 3, other
conditional 154, unconditional zero. No new concrete claim. The all-free
screen 663 overstates usable rows by ignoring host identity and opaque
values; gap 345. Graph ceiling 368 to 370. Next: complete writer coverage
for 118 fields (489) over reading fields in 73 blocked returns (444).

### Round 114 — separate writer coverage from stored values

First index all relevant host/site pairs and check active definitions.
Then evaluate each RHS, including a return-bound fallback for a store
whose value reaches method exit unchanged through branches. Do not cross
ensure, tuple returns or transformations. Preserve nil and storage review.

118 fields: 79 passed the index under the existing coverage assumptions.
Failures: scope 13, dynamic 12, hidden implementation 7, other writer 5,
unloaded 2. Of 164 host/site pairs in the 79, 34 bounded across 15 fields.
One branch fallback fired. Every field still had a gap (first failures
include 18 definitions, 13 unknown inputs, eight opaque receivers).
The whole-row screen 489 exceeds the identical 318 witnesses by 171.

Rounds 112–114 gained one. Instead of more RHS rules, compare discharging
actual-argument dispatch reviews by full caller replay (82 paid parameter
reviews, never waive external coverage) with importing independently
checked boundary contracts (risk of circular evidence). Try the former
in the next open round, preserving every unverified obligation.

### Round 115 — replay parameter dispatch (open experiment)

For a whole parameter, reconstruct visible calls, binding and actual
sources under A. Require exact agreement on the source/literal set.
Reject mixed destinations or additional operand reviews. Retain unrelated
gates and all prior assumptions. Replace verified per-edge dispatch with
the existing paid per-method entry coverage obligation. The latter still
covers unobserved calls. No claim of closed-world caller discovery.

156 candidate formals, 17 certified. Of 82 previously paid parameter
dispatches, 20 matched, 16 had no anchor, 11 were outside the eligible
shape, and 35 failed other checks. 16 method coverage charges added.
Blanket waiver replay 349 (optimistic comparison, not an optimum); gap
30. At 393 charges (193 reviews, 69 external, 125 slots, four A) one
symbolic result entered, none left. 318 to 319 (35 + 284; 55 concrete,
264 symbolic). Product only 12, A only 129, both 32, A with RBS 4, all
three 3, other conditional 139, unconditional zero. Three withdrawals
blocked the new proof. One of the 898 reentered, no new finite receiver.

Next compare blocked returns containing constant references (224, whole
row ceiling 598) to fields (118, 489). Resolve lexical constant identity
through argument and result chains; reject shadowing and reassignment.

### Round 116 — constant values across frames

Preserve a resolved class or module object as a singleton through local
reads, argument binding, normal returns and subsequent dispatch. Carry
product evidence for singleton seeds. Reject unstable or shadowed names,
pending loads and unknown receiver arms. A singleton is not its instance.

Of 224 screened returns, 96 reached a constant value, 86 resolved at
least one, 83 attempted singleton lookup. Among those 83, 48 stopped at
definition identity. Across all 224, 47 encountered a macro location.
No full proof; identical 319 witnesses at 393 charges, 279 below the
free screen of 598. No new concrete claims or finite receivers.

Next screen calls whose names lack any explicit indexed app definition
(399 returns, 776) versus fields (118, 489). Resolve generated and
library implementations through pinned declaration provenance. A shared
source line alone cannot identify a generated method or its return.

### Round 117 — pinned declarations at intermediate and terminal calls

Match the active owner, side, name and line against a direct declaration
in the pinned file. For generated methods support explicit symbol lists
and an adjacent frozen list of symbols, rejecting unknown options and
computed names. Identity alone is never a type. Intermediate calls need
a verified contract or a body proof. Terminal external bounds are charged
and new ones must be reusable. Contract-only proofs retain RBS evidence.

399 screened returns, 129 attempted pinned declaration lookup. 56 reached
ordinary definitions and 19 generated declarations. All 75 lacked gem
signature files. Two single-use proposals rejected. Identical 319 witnesses
at 393 charges, gap 457 to the free screen 776. No new concrete claims.
Next compare entry argument reconstruction for invisible calls and
unsupported formal or actual shapes (198, ceiling 571) with fields
(118, 489). Callback registration and argument omission need evidence;
a default alone never bounds an externally supplied argument.

### Round 118 — supplied and omitted entry arguments

Track supplied and default operands per formal, including a default that
reads an earlier parameter without intervening writes. Project invariant
post arguments after a splat and recognize immediate native Method calls.
Keep the entry review, and price unusable boundary inputs separately.
No invocation is inferred from the mere presence of a default.

Of 198 blocked parameters, candidate sites supplied 81 and omitted 14,
with nine overlapping. These are partial bindings, not coverage proofs.
69 lacked an anchor, 22 had unknown sources and 19 required aggregate
binding. No complete row, no new claims. The 24 traces with a finite
receiver subexpression do not establish finite parameters or enumerate
unobserved inputs and write paths. No Backbone restart evidence.
The free screen of 571 exceeded the identical 319 witnesses by 252.
Next compare local read flow (283 returns, screen 658) with fields
(118, 489). Distinguish capture writes from read-only captures and keep
unknowns on escaping or rebound paths.

### Round 119 — lexical cells and escaping writers

Compare Prism read/write depth with block nesting. Ignore an inner
shadow, retain ordinary reaching definitions for read-only captures,
and refuse a captured writer unless an immediate native yield is
verified. Fall back to the union of all supported writes to a cell,
including nil when entry initialization is not established. A provider
decision bounds an operand only; it cannot resolve receiver identity.

Among 283 blocked returns, the syntactic screen found 224 without
outer block captures, 51 read-only and eight with writes. Demanded
paths encountered five read-only cases and two escaping writers. Of
12 all-write attempts, seven stopped on unsupported RHS, three complex
stores, one unknown input and one non-call. No complete new proof.
Identical 319 witnesses, gap 339 to the free screen 658.
In the next open round examine the 22 paid field dispatches separately
from storage coverage. Never waive an unproved writer obligation.

### Round 120 — verify field RHS dispatch (open experiment)

Reconcile the field index against active writer bodies on every host.
Require matching store multiplicity and destination, including exact app
definitions for charged providers outside the slot inventory. Preserve
all storage, initialization and identity premises, other gates and
external charges. Only the verified dispatch gate is discharged.

15 of 52 verified, including 12 of 22 previously paid. Of the paid set,
two each stopped on dynamic writes, inheritance, location and shape;
one each on a hidden writer and a writer declaration. Blanket field
dispatch waiver replay 326, gap three. Graph ceiling 370 to 372.
319 to 323 (35 + 288, 55 concrete, 268 symbolic). Reviews 190, external
70, slots 128, A four. Product only 13, A only 144, both 32, A plus RBS
four, all three three, other conditional 127, unconditional zero.
Four entered, none dropped; all symbolic, none in the 898. Removing
each of 14 individual charges blocked the corresponding new proof.

Rounds 118–120 gained four. Instead of more gate reductions compare
path-sensitive fallback results (230 blocked returns with branching
or short-circuit control, free screen 604), field coverage (118, 491)
and controller returns (66, 439). Try the first: preserve false and nil
and reject unknown truthy alternatives or unverified exception paths.

### Round 121 — short-circuit result paths

Separate nonlocal returns from normal short-circuit results. Filter the
left operand only on its returning path, preserve symbolic bounds in
truthy position and keep both falsey values when input is unknown. Join
local definitions at the exit. In an if arm reading just the unique
assignment at the right end of an AND guard, the skipped assignment
cannot supply nil. OR does not have this property. Retain rescue arms.

230 screened, 144 reached a result join, seven joined local definitions
and two matched guarded reads. 56 had a single exit, 30 stopped on
definition identity. One new symbolic result, none lost or newly finite
in the 898. All four individual withdrawals blocked the new proof.
323 to 324 (35 + 289; 55 concrete, 269 symbolic), gap 280 to the
whole-row screen 604. Graph ceiling 372 to 373. Reviews 190, external
71, slots 128, A four. Product only 13, A only 145, both 32, A with RBS
four, all three three, other conditional 127, unconditional zero.
Next compare hash and keyword flow (150 returns, ceiling 525; avoid
key overwrite and coercion mistakes) with fields (118, 492; all writes).

### Round 122 — ordered hash and keyword entries

Resolve literal symbol/string keys in evaluation order, including
nested literal spreads, native merge, and straight-line literal updates
without escape. Rebind keyword packets after overwrites. For a fresh
terminal hash require every surviving value to have a concrete type.
Unknown coercion or a possible alias prevents projection.

150 screened returns. 18 reached keyword handling, 15 reached a lookup
and one fresh terminal hash had an unknown value. No observed overwrite
proved a result. 26 definition failures and 14 missing concrete hosts.
Same 324 witnesses at 393 charges; gap 201 to the free screen 525.
Next compare singleton methods and owners without a confirmed class
(142, ceiling 516; check both extension and instance hosts, leave missing
definitions unknown) to field coverage (118, 492; all writes needed).

### Round 123 — instance and singleton hosts

Enumerate concrete instance ancestry and singleton ancestry separately.
For a singleton definition require its owner's singleton marker, including
inherited hosts. For a module instance definition check both inclusion
and extension. Require active body identity on every host and join all
normal exits. A shadowed body might execute via super and cannot be
silently omitted.

Of 142 returns, 54 passed instance checks and 61 singleton checks, none
both. 26 lacked hosts, one failed owner lookup. Two provisional nil-only
results were wrong: Array#one? counted truthy leaves, hiding the tail
beside a bare return. Require size == 1 and test both a known tail and
an unknown tail. Both false positives now stop. Identical 324 witnesses
at 393 charges, gap 192 to the 516 screen. No new finite receivers.

Rounds 121–123 gained one. Pivot from host and exit classification to
composing argument producers with consumers. Nested calls in arguments
screen 213 returns (590): reject incomplete binding and unverified
dispatch and never dispatch on a symbolic result. Field coverage screens
118 (492) but needs every write, including external writers.

### 124. Producer frames

Match consumer parameters before interpreting nested call arguments.
Evaluate demanded producers in the caller environment. A verified but
opaque terminal producer can use one shared paid bound. Such a bound
cannot select a receiver. Keep argument-independent exits separate and
reject incomplete bindings, including forwarded arguments.

213 blocked returns contained calls inside arguments. Only one reached
a demanded call operand, and no complete proof survived. First stops
included 49 definition failures, 25 unknown inputs, 17 storage failures
and 14 missing concrete hosts. The broad 590 screen assumed every row
could be supplied for free. The gap remains 266. All 324 outputs and 393
charges reproduced byte for byte, with no new finite receivers. Next
use the fifth-round experiment to verify dispatch via local aliases,
preserving the charged source and rejecting ambiguous reaching writes.

### 125. Local aliases in dispatch review (free experiment)

Follow reaching definitions of a local receiver through assignments and
branches. Check every origin against the same destination, retaining
source prices and independent gates. Reject a missing path, captured
write, late definition or replacement constructor.

134 method dispatch gates remained. No local receiver appeared among
name-matched return calls in indexed bodies. 42 failed receiver checks,
30 flow, 22 token alignment, 15 exit position, 14 multiplicity, nine
edge shape and two body lookup. No gate removed. The 336 replay with
all method dispatch gates waived is an optimistic comparison only.
Identical 324 outputs at 393 charges, no new finite receiver.

Next compare 220 blocked parameters with same-name calls taking
arguments (free ceiling 596) against 118 fields (492). Use the former
to test partitioning actuals by verified destination. Names alone do
not establish a call. Keep unresolved callers and external coverage
as obligations. Fields would require all writers.

### 126. Partition parameter inputs by destination

Replay zero-charge sources and preserve each concrete receiver proof as
a dependency. A receiver bound with even one symbolic member cannot
select a definition. For a finite set split between verified definitions,
keep the actual on each matching arm, charge participation separately
from coverage, and never treat an unknown block context as a match.

220 parameters had name matches. 91 had at least one confirmed route,
95 had a mixed route and 37 had a route elsewhere (overlapping).
Neither new rule fired. First failures included 46 unknown sources, 36
unverified producers, 22 without a confirmed route, 15 indirect calls
and 14 unresolved destinations. No new finite receivers or adopted
types. Identical 324 outputs at 393 charges, 272 below the 596 screen.

Rounds 124–126 gained zero. Stop refining dispatch. Compare storage
lifetimes (118 fields, free ceiling 492) with literal container shapes
(94 returns, 468). The latter risks escaping mutable aliases and falls
below 100 sites. Next track storage from initial nil through writes
across method boundaries, retaining unverified external writers and
rejecting assumptions that initialization always precedes reads.

### 127. Storage lifetimes

Compute an inclusive lifetime bound across method bodies. Follow direct
copies, local aliases and verified plain readers on the same owner.
Visit each source field once, even through cycles. Retain initial nil,
all overlapping writes and each storage review. A reader with another
statement or a hidden writer cannot establish an identity copy.

118 fields screened. 79 passed writer inventory. 13 failed scope, 12
dynamic writes, seven hidden writers, five writer macros and two unloaded
owners. The one observed copy also had unscoped writes. No new complete
bound or finite receiver. The free ceiling 492 exceeds the reproduced
324 by 168. All outputs and charges match the preceding round.

Next compare 117 returns containing calls with blocks (ceiling 492)
with the exhausted storage screen (492). Choose block results on the
tie. Distinguish normal block completion from early exits and retain
unknown yield and invocation counts.

### 128. Block completion and escape destinations

Keep the established symbolic charge per app and implementation for
all normal returns, including callback effects. No assumption about
yield count. A next stays within that bound. Join a direct break at the
call and a nonlocal return at the method, including inside nested blocks.
Reject unbounded escapes and dispatch on opaque bounds. Keep rescue tails.
A useful universal bound remains a decision obligation, not a concrete
claim inferred from the block.

117 returns screened. 14 proposals, five removed by the existing shared
external decision filter. Inspected all nine remaining exits: two rescue
tails and one bare return include nil. Removing each of the nine required
charges separately invalidated the corresponding result. Four shared
external bounds supported nine incoming outputs. One old output displaced.
No new finite receiver in the 898. Graph ceiling 373 to 382. Free screen
492, actual 332, gap 160. Stops include 21 definition failures, 14 unknown
inputs and 11 absent concrete hosts.

324 to 332 (35 plus 297; 55 concrete and 277 symbolic). 187 reviews,
75 external bounds, 124 slots and four A. Product only 12, A only 154,
both 32, all three 3, A with RBS 4, other conditional 127, unconditional
zero. Next compare chained receivers (330 returns, free ceiling 717)
with fields (118, 501). Test composition of normal bounds with verified
intermediate contracts. Never use a paid symbolic result to pick a host.

### 129. Intermediate contracts and terminal completion

Match pinned signatures at intermediate and terminal calls, including
block presence and keyword shape. Use container heads for lookup only.
Require all possible hosts and retain separate escape destinations.
Keep the repeated-use filter for any new paid implementation bounds.

330 blocked returns screened. 100 attempted intermediate contracts.
One resolved and then failed lookup. First stops included 85 definition
failures, 48 unknown inputs, 36 storage failures and 25 opaque receivers.
No new witness or finite receiver. Identical 332 outputs and charges.
Gap 385 to the 717 free screen.

Rounds 127–129 gained eight symbolic outputs, no concrete gain.
Shift away from adding return rules. Compare certifying individual
formal dispatch reviews (65 paid indexed gates) with storage completeness
(12 paid storage reviews requiring external writer coverage). Use the
next free experiment for the former. Require evidence tying each gate
to its actual invocation and keep unrelated sites and coverage paid.

### 130. Site reviews (free experiment)

Correction for 128–129: the budget was 393 and the replay used 390
(187 reviews, 75 external, 124 slots, four A). The 332 outputs stand.

Reconstruct actuals and match by origin instead of row order. Require
every occurrence of the same origin to resolve here. Keep unresolved
origins paid. For call operands require all possible hosts to resolve
to the exact producer body and retain the producer type dependency.
Keep coverage paid per method. Across 139 candidate formals, five
matched. Six of the 65 paid indexed formal gates were replaced by five
coverage reviews. Three previously unused charges plus the one saved
funded three other reviews and one slot. Withdrawing each separately
invalidated the new result. No displacements or new finite receivers.

332 to 333 (35 plus 298, concrete 55 and symbolic 278). 189 reviews,
75 external, 125 slots and four A. Product only 13, A only 159, both
32, all three 3, A with RBS 4, other conditional 122, unconditional
zero. Waiving all formal dispatch gates replayed 358, gap 25. Next
compare branching exits (184 returns, free ceiling 568) and fields
(118, 501). Try composing shared charged endpoints across branches
without requiring a concrete anchor. Include every normal exit,
especially bare returns and rescue fallthrough.

### 131. Complete branches with shared endpoints

Require a bound for every normal exit, allowing different paid endpoints
on each arm. Count bare returns and absent else paths as nil. Follow
locals after a merge, rejecting incomplete origins. Retain the existing
shared external decision filter, rescue paths and distinct block escapes.

184 screened returns. 113 reached multiple exits including six joins
through a final local. 15 tried a paid branch provider and six resolved
at least one, but none completed all paths. First stops included 44
single exits, 21 definition failures, 17 unknown inputs and 17 opaque
receivers. Same 333 witnesses at 393 charges. Free ceiling 568, gap
235. No new concrete result or finite receiver.

Next compare constant-receiver calls (180, ceiling 565) with fields
(118, 501). Test class-object flow through verified factory returns
and singleton contracts. Keep class objects distinct from instances,
reject unstable constants and require every possible dispatch.

### 132. Class objects as intermediate receivers

Carry a class object from a verified constant, class-side self, product
signature or fixed singleton contract. Resolve its next call on the
singleton chain, covering subclass objects and checking every union arm.
Reject unstable names and unknown alternatives. Do not publish a class
object as an instance type.

180 screened returns. 56 attempted intermediate contracts and one
resolved, but no verified singleton dispatch. First failures included
57 definition mismatches, 16 storage failures, 15 absent concrete hosts
and 13 unresolved constants. Identical 333 at 393 charges. Free ceiling
565, gap 232. No new concrete result or finite receiver.

Rounds 130–132 gained one symbolic result. Pivot to dependencies of
the existing witnesses. Waiving 154 paid dispatch gates gives a bound
of 392. Supplying 125 paid locations for free gives 483. Of these, 100
have no current route. Choose the latter: trace from paid locations to
verified origins across parameters, fields and returns, retaining all
coverage obligations. Reject circular support and never let a paid
location count as its own output.

### 133. Trace paid locations backwards

Rebuild missing roots with ordered actuals, writer coverage and shared
return bounds. Trace source dependencies through all three kinds of
location to the next paid or blocked input. Withhold each root separately
and replay forward, so cycles and empty frontiers cannot certify a type.
Existing reviews survive. No inference from a consumer back to an input.

125 paid locations (54 returns, 50 parameters, 21 fields). None could
be withdrawn with the rest fixed. Of 25 existing routes, 15 terminated
at one review (six consumer, nine storage), a one-for-one exchange.
No new route for the other 100: 16 definition failures, ten missing
anchors, nine unknown inputs, one single-use proposal and other stops.
Identical 333 outputs and 393 charges. Gap 150 to the free screen 483.
No additional concrete or finite result.

Next compare 214 blocked returns with an implicit no-argument send
(ceiling 599) with 118 fields (501). Follow verified reader and delegation
chains to their shared source. Check owner and definition on every host,
retain storage coverage, and reject dynamic forwarding or unknown cycles.

### 134. Reader and delegation paths

Follow single-expression readers and argument-free forwarding bodies on
each concrete host, including a direct return. Keep field identity, all
writes and initial nil. Stop recursive forwarding on a repeated host,
method side and definition. Require a pinned active implementation for
a delegated external decision and retain the shared-use filter.

214 returns screened. 125 attempted lookup, eight reached generated
readers and four reached explicit forwarding. The 12 paths stopped on
four further lookups, two opaque receivers, two storage failures, one
capture, one generated body, one unverified reader and one forwarding
super. None reached a reusable paid endpoint. Identical 333 outputs and
393 charges, gap 266 to the 599 screen. No new finite receiver.

Next use the fifth-round experiment on 11 paid outer dispatch gates.
Recheck original expression alignment, receiver provenance and all
possible destinations. Preserve intermediate charges and reject stale
indices or incomplete evidence.

### 135. Outer dispatch reviews (free experiment)

Align the complete group of outer gates with normal call exits, including
repeated targets and bare returns. Check caller identity and the destination
for each receiver, reject escaping blocks, and keep every intermediate
charge and return dependency. No gate index alone proves a match.

Verified all 13 outer gates (11 previously paid). Reached the 336 replay
with all outer gates waived. 333 to 336, three incoming symbolic results,
none displaced. All ten individual withdrawals invalidated their respective
new witnesses. No new member of the 898. 392 charges (182 reviews, 77
external, 129 slots, four A). 35 plus 301, concrete 55, symbolic 281.
Product only 13, A only 160, both 32, all three 3, A plus RBS 4, other
conditional 124, unconditional zero. Graph ceiling 382 to 383.

Rounds 133–135 gained three symbolic results. Change direction from
verifying dispatch to reconstructing indirect entry inputs. Compare 198
blocked parameters with missing calls or unsupported shapes (584) with
118 fields (502). Prefer the former. Require registration and invocation
evidence together; preserve uncertain external calls and never use a
default as the sole bound for an optional argument.

### 136 — Captured entry points

Of 198 inputs blocked on missing callers or argument shape, none had a
verified single-use method handle or native array iteration route. Of three
job forms, two lacked constant resolution and one lacked verified dispatch.
Do not infer argument identity through serialization or callbacks. The
optimistic screen of 584 exceeds observed coverage by 248. All 336 proofs
were unchanged at cost 392. The next screen combines 118 fields and 70
returns reading instance state (573 optimistic), ahead of 91 container
returns (475). An intervening write can invalidate a helper's stored value.

### 137 — Adjacent helper stores

Check the actual host and source location for a same-object helper ending
in a direct field write. Use the literal or product return on immediate
read only, keeping storage review for a second field. Early returns,
intervening sends and late definitions cannot justify this transfer.
Among 118 blocked fields and 70 blocked returns no evaluated read reached
the adjacency check successfully. Earlier stops included opaque receivers
(28), definition failures (26) and unknown inputs (24). Coverage stayed
336 at cost 392, 237 below the 573 screen that grants every site.
The next screen includes keyword hashes alongside array/hash syntax
(169 returns, ceiling 555 vs 108 with blocks, 493). Mere presence in a
body does not imply result dependence. Open splats and mutation can
invalidate a proposed element or keyword bound.

### 138 — Literal argument packets

Normalize nested array and symbol-keyed hash spreads before binding.
Read literal indices and keys only with verified native access, at
creation or in a single-expression callee. Reject open spreads,
duplicate keys, prior mutation and late overrides. Of 169 candidate
returns, 31 packet calls were visited and no projected element reached
a result. Definition (33), input (20), host (17) and storage (16)
failures were common. The optimistic 555 screen was 219 above the
unchanged 336 at cost 392. No new output to validate.

Rounds 136–138 gained zero. Granting all dispatch reviews or all
external bounds separately yields a ceiling of 392 each, only 56 above
current coverage. Instead test path-sensitive elimination of infeasible
exits using predicates already present in the source. The 222 blocked
returns containing conditional syntax screen at 607. This is a loose
upper bound. A repeated call may change value and a stale guard after
reassignment cannot exclude a branch.

### 139 — Feasible exits

Extend repeated local checks to short circuit expressions, subjectless
case arms and truth values from literals or product parameter types.
Keep each product premise. A later write invalidates the old fact.
An unspecialized pass must account for every explicit return before
discarding infeasible paths. Of 222 returns, 126 had no removable exit,
70 had unsupported structure, 21 lacked a host, one lacked definition
identity and four failed flow analysis. The syntax screen (607) was
271 above observed coverage. All 336 proofs at cost 392 were unchanged.

For the next exploratory round, 61 paid indexed parameter dispatch
checks remain. Test whether the same call and destination can be proved
across sibling formal parameters, retaining caller coverage and every
unresolved origin. Equal argument types alone do not identify a call.

### 140 — Sibling formal dispatch (exploratory)

Of 61 paid indexed formal dispatch reviews, 49 destinations had only
one paid formal and two had two. For the latter four rows, reconstruct
the sole lexical call to the same destination, match each positional
operand to an unchanged caller parameter, and reject shadowing, extra
origins or nested dispatch. One paid check per call still has to confirm
its destination and complete caller coverage. Keep every operand premise.
Previously four charges, now two, the maximum saving for these pairs.
All 336 target IDs retained at cost 390 (180 reviews, 77 external,
129 slots and four definition assumptions). Seven proofs depended on
the shared reviews. Each of 17 individual decision withdrawals broke
the corresponding proof. No change in concrete or symbolic counts.

Next compare missing call results (236, ceiling 622), missing receivers
(108, 493), and local or unknown values (69, 454). For the first,
recover original graph messages and verify output witnesses across all
operands before rebuilding a row. A receiver type cannot stand in for
the output. The other screens risk incomplete host sets or stale locals.

### 141 — Recover messages before result transfer

Rejoin the original priced graph with the frozen AST by receiver and
call offsets, names and ordered gate identities. Recheck every step
against the definition table. Keep product dependencies, existing
coverage gates and any outer dispatch fee. Only the actual result may
flow, including a previously priced universal provider when applicable.
Among 236 blocked outputs, 202 stopped at receiver construction, 13 at
the first send and 21 at alignment. No recovered row, so all 336 proofs
at cost 390 remained identical, 286 below the optimistic 622 screen.

Rounds 139–141 saved two checks but added no outputs. Shift from
forward reconstruction to checking candidate implementations backwards
against explicit receiver constraints (108 receiver stops, ceiling 493).
Never infer a closed set from a method name. Compare with extracting
contracts at external roots (104 distinct sites, ceiling 488, risk of
argument-dependent results) and resolving local/unknown operands (69,
454, risk of reassignment). All ceilings grant their entire cohort.

### 142 — Reverse lookup with receiver constraints

Index definitions first. Require a stable positive class test (native
Module#===, including case arms) or complete literal or constructor
origins. Check all subclass destinations and retain paid dispatch.
Rebinding, a custom case comparison, or any unknown arm blocks transfer.
Of 108 sites, 106 had indexed names. Two had no definition, ten failed
scope analysis, 92 lacked a receiver proof and four reached pinned gem
code without a complete result. Three had unsupported exits and one an
attribute declaration. No new output. Coverage remained 336 at cost 390,
157 below the optimistic 493 screen.

Next test external roots (104, ceiling 488), preserving any argument
dependence. Missing callers (89, 473) and local/unknown operands
(69, 454) fall below threshold and risk missed entries or reassignments.

### 143 — Operand-sensitive external roots

Match external tokens against actual dispatch before selecting a fixed
signature. When no signature resolves, check the pinned definition
against the call, bind actuals to formals, then require every exit to
resolve. Keep product dependencies and reject unknown nested receivers.
All 104 sites still stopped at the root. Diagnostic events (not unique
sites) included 33 unsupported exits, 32 missing definition matches,
four unknown nested receivers and one unsupported nested call shape.
All 336 proofs at cost 390 were unchanged, 152 below the free screen.

Next compare shape-independent results for complex or external calls
(110, ceiling 494), formal binding (103, 488) and expression/control
flow (46, 430). The first needs coverage across overloads and block
escapes. The others risk omitted actuals and overlooked exits.

### 144 — Shape-independent normal returns

Union every overload, including optional and implicit nil. Reject the
family on an untyped signature, unresolved result variable, or escaping
block. A pinned Ruby fallback requires a matching lexical definition
and literal results on every exit. Retain the outer dispatch review.
Of 110 targets, 79 stopped at receiver inference, 11 at block checks,
five at scope, four at absent names and two at lookup. Nine reached
contract checks and none passed. The free ceiling of 494 exceeded
actual coverage by 158. All 336 proofs at cost 390 were unchanged.

Rounds 142–144 added zero. Move from output contracts to complete
argument binding for unsupported formals (103, ceiling 488). Test rest
element bounds separately from container types and retain the coverage
fee. Compare with reconstructing invisible entries (89, 473) and local
operands (69, 454), risking missing callers and stale reads respectively.

### 145 — Rest elements across caller packets

Bind positional arguments after reserving trailing parameters and remove
declared keywords before collecting keyword rest values. Keep coverage
paid. Reject an empty family, unknown expansion, or use of a rest element
as its container. A separate paid input bound cannot establish dispatch.
Of 103 formal targets, ten were positional rest, nine keyword rest and
84 ordinary. No verified entry for 42, 14 unknown receiver types and 12
indirect routes were the largest stops. No new output, 336 at cost 390,
152 below the free screen.

Combine the 42 unanchored formals with the disjoint 89 missing callers
for a 131-site entry screen (516). Trace superclass calls to the active
ancestor body and preserve caller coverage. Forwarded defaults and
intervening modules can invalidate a positional match. Local and unknown
operands (69, 454) and control/expression (46, 430) remain below threshold.

### 146 — Superclass entry binding

For explicit super, bind actuals to the first matching definition after
the current owner. For implicit super, forward unchanged required
parameters only. Check instance and singleton ancestor lists, including
extended modules, and preserve caller coverage. Reject optional implicit
arguments, mutation, shadowed destinations and ambiguous ancestors.
Of 131 targets, 20 same-name comparisons across method packets (8, 5,
0, 7 by app) had no matching ancestor suffix. No new entry or output.
All 336 proofs at cost 390 remained unchanged, 180 below the free screen.

Next test alternate names for the 102 required positional targets
(ceiling 486). Check original definition identity and call position,
since aliases can retain a replaced body. Local/unknown operands (69,
454) and expression/control flow (46, 430) remain below threshold.

### 147 — Alternate entry names

Match an alternate method name by original name, source path and line.
Check actual receiver ancestry, reject late or replaced bodies, retain
the direct calls and paid caller coverage. No matching alternate label
was present for the 102 required positional targets. Coverage stayed
336 at cost 390, 150 below the 486 free screen.

Rounds 145–147 gained zero. Change from recovering callers to testing
explicit dispatch obligations. Of the blocked returns, 223 contain an
explicit receiver send with at least one same-name app definition.
Granting a result at one new review per target screens at 580. This
is optimistic: each unresolved occurrence must be charged separately,
and names alone cannot prove coverage. Keep hypothetical outcomes
separate when a destination cannot be confirmed. Compare with local
operands (69, 454, stale values) and control flow (46, 430, missed exits).

### 148. Charge explicit application destinations

Screen 223 blocked returns containing an explicit send with an application
namesake. The optimistic 580 assumes every such return clears for one review.
Require every exit, argument binding, host and source identity. Charge each
distinct send span including implicit producers used as receiver evidence.
First stops: no matching candidate 81, shape 40, receiver 37, flow 24,
implicit exit 21, other 17, caller 2, different body 1. No new proof.
The same 336 outputs use 390 decisions. In a separate sensitivity run only,
assuming unknown receivers reach matching application bodies links 25 rows
with 31 obligations. Reselecting yields 352 (+24, -8), including 26 proofs
depending on that unsafe hypothesis. Never export those as inferred types.
Next screen: 165 returns with explicit sends and no application namesake
(optimistic ceiling 530 including one review per return). Require pinned
library evidence and reject unknown overrides and uncovered exits.

### 149. Follow pinned library calls through receiver expressions

The complementary 165 blocked returns have explicit sends but no application
namesake on those sends. Check implicit hosts too, walking receiver calls
through ordered assignments and charging each span. Require verified library
origins and all matching overloads for every host. Generic container heads
can drive a subsequent lookup only. Preserve all exits and prior gates.

First stops: unknown receiver 42, no gem signature files 41, unverified
origin 32, unsupported call shape 30, lookup 6, other expression 5, control
flow 4, no matching signature 2, unknown path 2, spread 1. No complete row
or new signature. The optimistic ceiling of 530 assumed one review solves
each return. Actual outputs and provenance match round 148 byte for byte:
336 for 390 charges. Next free experiment: check whether the very same
send has a paid formal coverage check and a separate paid return dispatch.
Only the identical destination and source occurrence could share a review.

### 150. Joint formal and return reviews (free experiment)

Replay the source pass index by argument node identity. Require a single
tail send on self, the same callee, the same ordered formal edges, and
a paid dispatch premise distinct from any operand checks. Reuse that
occurrence's formal dispatch token on the result. Never remove caller
coverage or the need for the callee's result. A second call to the same
method must keep its own charge.

Among 45 method-source edges on dispatch-gated method rows, 13 had a
formal in the graph, nine had a formal gate, and none had both sides paid.
No eligible substitution even off the selected paths. Thus no incremental
capacity. The previous 336 witnesses and dependencies are byte-identical.

Rounds 148–150 added zero. Shift from proving sends to checking what a
known outcome implies about storage. Compare broad one-review relaxations:
118 blocked fields (488), 103 unsupported parameter shapes (476), 89 absent
callers (463). These ceilings assume all corresponding rows become available.
For fields, require that every relevant store necessarily returns its value
from a method with a usable result premise. Reject intervening control,
hidden writes and circular justification. Include initial nil. Parameter
binding would have to cover all default and keyword paths. Entry contracts
would have to exclude unaccounted callers.

### 151. Carry a successful store through the enclosing return

Round 35 already covers direct terminal assignments. Follow the continuation
after each write through local copies, branch exits and explicit returns.
A method result bounds a write only when that write necessarily returns
the assigned value. Exclude captured variables, intervening calls, field
rereads, tuple returns and handlers that may replace a return. Keep initial
nil, storage coverage, all overlapping hosts and the original result costs.
A result depending on the field cannot justify itself without a paid seed.

Of 118 fields, 79 passed inventory. Six had a return witness for at least
one store. Two still lacked scope, one had a hidden writer, one an unknown
input and one a failed lookup. One complete new path uses a product result,
two paid results and one storage review. Each individual withdrawal broke
the path. Its target already cost one decision. No change to the selected
336 or their provenance (390 charges), 152 below the optimistic 488.

Next examine the converse at entry. Across 321 blocked formals (103 shape,
89 no visible caller and 129 other), the broad one-review screen is 650.
Require a total identity path from the incoming argument to a usable result
on every invocation. A normal return alone cannot cover an argument if
execution can raise, rebind the argument or exit with a different value.

### 152. Require total identity before reversing a return into a formal

A method can reject an input by raising before it returns. Therefore
even a perfect normal-exit identity does not suffice. Check active source
identity and scalar bindings, exclude effectful defaults and operations,
and require the original binding at every explicit and implicit exit.
Local copies and branches may preserve identity. Reject a rebinding of
the input. Preserve the result premise and old gates and charge one
review of result coverage for the formal. No circular proof without a seed.

321 blocked inputs (103 parameter shape, 89 no visible call, 129 others).
First stops: 242 bodies outside the total fragment, 23 defaults, 22
constructors, 19 aggregate slots and 15 unsupported surrounding bindings.
No new edge. The one-review relaxation of 650 exceeds the unchanged
336 by 314. Decisions and provenance are byte-identical to round 151.

Next reverse a successful callee result through each enclosing caller.
This requires all possible callers, including indirect uses, to preserve
that result. Same-name sends screen 345 returns (670), literal symbols
76 (452), union 354 (674), assuming one review solves each target.
Choose the union. A name match cannot establish dispatch. Reject discarded
values, callbacks without a result contract and unknown forwarding.

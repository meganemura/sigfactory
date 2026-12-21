# Where do untyped arguments come from?

Hypothesis: a caller can be known while its actual argument depends on
a block parameter several methods upstream. Counting only the final
argument expression would understate this dependency.

Use the local body-enabled copies described in [the generation
experiment](21-pages.md), with generator f4a0ad8b and analysis on
ad64d103. Run these commands with a fresh output directory for each
application. Keep calls and diagnostics local.

```sh
bundle exec ruby verification/metrics/parameter_callers.rb "$app" "$out" --examples 0
bundle exec ruby verification/metrics/argument_origins.rb "$app" "$out/calls.json"
```

The second command reads facts and decisions from the gem and a
separate scarp call replay. It follows only the first recorded refusal
of the form “the value passed at … is untyped”. The unit is a distinct
owner, method and parameter. The caller inventory is narrower than
the application declaration inventory. A matching location, declaration
and argument type are necessary, and this analysis still trusts the
source and the replay to describe the same program. Rebuild both after
any change. Lexical ownership and the nearest local write are heuristics.

| Campfire 8a58768a | Direct | After following parameters |
|---|---:|---:|
| Block argument | 34 | 52 |
| Another parameter | 49 | 0 |
| Other value | 56 | 60 |
| Outside decision inventory | 0 | 26 |
| Ambiguous | 1 | 2 |
| Unmatched | 6 | 6 |
| Total | 146 | 146 |

Of 255 parameter decisions, 146 qualified. Following the 49 parameter
edges led 18 more slots to block inputs. Writebook 45422f2d had 74
decisions and zero qualifying refusals. A prior dispatch refusal can
hide a value dependency there. Neither application gained a type from
this analysis. Campfire had a partial check.

If a forwards x to b and b forwards it back, both slots remain cyclic.
Two same-line candidate calls are ambiguous. If the replay already
types the value, the match fails. These cases are regression tests.
The analysis does not establish caller completeness, the runtime
receiver or a block yield contract. A new caller can also invalidate
an earlier union. Before inferring from a block, check the receiver
and yield evidence separately, then rerun generation and compare RBS.

## Is the block producer resolved?

Match the enclosing block call by its source range independently of the
call receiving its variable. Attribute each terminal slot once, including
forwarding paths. Among the 52 block origins, 45 had an untyped receiver
and seven had a typed call with a declaration. A missing or duplicate
range is unresolved. A resolved call says nothing yet about what it yields.

Six of the seven slots depended on a single wrapper. The synthetic shape
is a nested library call yielding a value to an application block, which
conditionally yields that same binding to its caller. The library signature
has a nominal input. Can the caller use that input through the wrapper?

On an isolated copy of the same Campfire body run, remove the cached
decision file and rerun generation with a temporary intervention in
Skeleton#defined_methods. In each round change only the wrapper's optional
block input from unknown to the nominal type declared for the inner
library block. Keep the optional marker, unknown block return and all
other arguments. Do not change the Ruby source. Compare the initial and
final decisions with bin/typediff and independently parse the emitted
RBS against the same app and lib inventory. This experiment supplies an
assumption manually. No shipped generator rule makes this change.

| Measurement | Control | Assumed block input |
|---|---:|---:|
| Parameter decisions | 12/255 | 18/255 |
| Emitted parameter positions | 12/484 | 18/484 |
| Emitted returns | 30/888 | 30/888 |
| Emitted instance variables | 24/151 | 24/151 |
| Total emitted slots | 66/1523 | 72/1523 |

Only one signature file changed. No existing typed decision was lost
or changed. The additional block annotation itself earns no slot.

The synthetic [checker test](../../../verification/metrics/yield_replay_test.rb)
isolates a consumer calling upcase and a second one calling even? on
the yielded value. Both calls were untyped initially. A String block
input typed the first and exposed the second as invalid. Replacing
the producer's String with an Integer caused an argument mismatch
while consumers still trusted the signature.

A production rule requires evidence at every yield site, stable dispatch,
one ordinary argument, matching binding identity and a valid input type
at the yield. Reassignment, binding mutation, destructuring, keyword
conversion, splats, other yields and implicit forwarding through super
can break the argument. The experiment establishes neither a yield
count nor a return value. The proof obligation is to preserve the
input bound along all paths, withdrawing it if any premise changes.

The [single-value forwarding proof](https://github.com/meganemura/sigfactory/blob/28a1924e/verification/lean/YieldSource.lean)
separates the producer from the binding. The [output check](https://github.com/meganemura/sigfactory/blob/b280534b/verification/lean/YieldOutput.lean)
also requires a block or independent evidence that no yield can occur
when the block is absent. An optional input in this replay fails that
test. A wrapper may finish without yielding for one input but raise
LocalJumpError without a block for another. Making the block mandatory
would also remove the successful call.

A separate syntax count traversed app and lib with Prism. Of 26 method
definitions containing yield, seven had just one yield with a single
local read. Two of those seven had at least one direct same-name call
and literal blocks on all such calls. The counts by app were Campfire
10/3/1, Writebook 2/0/0, Lobsters 10/2/0 and CodeTriage 4/2/1,
using the pins from the generation experiment. Same-name calls mix
owners and miss indirect dispatch. They cannot establish completeness.

The stock frozen command rejected the modified signature as inconsistent
with the facts. Rerunning frozen stats with the same temporary producer
as generation gave 3286 typed calls of 5254, up from 3277. Error calls
remained at 67. The checker had already stopped on one expression in
the control. Treat both call samples as partial even though this version
of stats did not mark the interruption.

Frozen checks without a baseline reported 97 diagnostics each, including
one interruption each. Comparing file, location, diagnostic ID and
severity with multiplicity gave no additions or removals. Equal
diagnostic counts establish neither runtime safety nor absence of false
findings.

## Counting receiver expressions

Deduplicating the 45 untyped receiver slots by file and block call
range leaves 17 sites. Twelve direct calls account for 25 slots, one
addition for ten, one local assigned from a call for five, one constant
for three and two outer block inputs for two. Parentheses around a
single expression do not change its category. Addition alone gives no
evidence of an array or of element types.

For the largest site, a temporary signature experiment gave each operand
an array of pairs. Starting with the same Campfire body output, run
scarp directly with calls enabled in a fresh copy of app, lib, sig and
Steepfile. The control yielded 3247 typed calls out of 5254. Trying
a String first component, a Hash[String, untyped] second component,
or both produced 3254 in each case. The other component was untyped
when only one was specified. All four runs had 94 error calls and 143
diagnostics. These checker runs did not regenerate signatures. The
extra seven calls are not evidence for the component types. No guarantee
about external data or mutation has been established.

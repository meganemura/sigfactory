# Passing a block input through a private method

One library call can supply the input to several private methods.
The motivating source census found 52 parameter refusals downstream of
block variables in Campfire, six at one wrapper. Test whether those six
depend on one missing block input by generating signatures again in
each round. Do not use the return type of the producer as the input.

## Experiment

Use Ruby 3.4.10, scarp 0.3.3 and the pinned Campfire 8a58768a bundle
prepared by the target scripts. Enable types_from_bodies in both copies.
Compare SIGFACTORY_YIELD_INPUT=0 and 1, running bundle exec sigfactory rbs,
then stats --frozen --json and check --no-baseline --frozen --json.
Inspect the emitted RBS, the stored decisions and the diagnostic inventory
separately. The application has an incomplete check.

The experimental rule matches a private instance method with one
ordinary yield of an unmodified library block parameter. It requires
one producer at its source line and the checker's unique declaration
and exact nominal receiver. The first reviewed input is the standard
Net::HTTP#request block parameter from net-http RBS. A required block
on the private wrapper receives Net::HTTPResponse. The block result
remains unknown. The next round can use this type at local call sites.
Cache the inputs with the decisions and include them in convergence.

## Limits

A runtime selector can replace the target. Even standard dispatch on
the HTTP client does not establish the value passed by a customized
request. All paths into the response handler need independent evidence.
The experiment rejects forwarding, multiple yields, reassignment, lambda
bodies, nested registration and ambiguous sites. Anonymous forwarding
can hand the same outer block to a second method, which can supply an
unrelated value. Requiring a block can reject a valid call where no
yield occurs. Keep this disabled.

The conditional YieldBranch and YieldRelay models cover the value
received on a taken path under explicit premises. Neither verifies
the observed application. No claim about invocation count or result
follows from the block input.

## Initial result

An earlier version used an optional outer block. Generation produced
18 typed parameter decisions after five rounds versus 12 after three
rounds in the control. Both reported three methods and 30 variables
from bodies. The cached results from this first experiment failed the
frozen input check after generator edits. Discard that comparison for
call counts. An absent outer block can still reach yield. The optional
version was rejected.

## Required block

The required variant also reached 18 typed parameter decisions in
five rounds. Comparing emitted declarations against the same app and
lib outline gave the following local results.

| Setting | Return | Parameter | Ivar | Total |
|---|---:|---:|---:|---:|
| Bodies | 30/888 | 12/484 | 24/151 | 66/1523 |
| Bodies plus required relay | 30/888 | 18/484 | 24/151 | 72/1523 |

The input itself is outside the slot denominator. The six new slots
are downstream argument declarations. The change in total is 0.394
percentage points. This is a local partial sample. CI observed a
different control and must be compared to its own baseline.

A frozen rerun at 45e547ab produced the same required-block signatures.
Typed calls rose from 3277 to 3286 out of 5254. Both runs had 67 error
calls. The no-baseline checks each produced 97 diagnostics including
one interrupted check. The multisets of file, line, column, diagnostic
ID and severity matched. This provides no count of adjudicated false
findings. A caller without a block and a nonstandard request remain
independent gates for adoption.

## Caller evidence

A required block may be too narrow when an invocation returns before
the yield. A global screen for any bare call without a block removed
the only Campfire candidate because unrelated receivers use the same
method name. Discard that version. Join calls by resolved declaration
and require a nonempty set of unique typed callers with a literal
block at every observed site. Reject ambiguous source lines, block
passes, unresolved alternative targets in a union and observed alias
or reflective references. A direct caller resolving only to another
owner does not count. Unknown callers absent from the check, inherited
dispatch and library replacement are still open assumptions.

At 820338ee with body inference on the same local partial sample, the
relay still produced 18 typed parameter decisions after five rounds
against 12 in the control. Its RBS tree matched the earlier required
relay byte for byte. The caller tests passed with 76 assertions across
five cases and Steep checked both changed Ruby files. This is a
default-off experiment. Comparing owner, method and parameter against the
84490c9e lookup replay found zero shared additions between the two
sets of six. A joint run must check whether the gains compose.

## Rechecking the caller set and losing support

Verify supplied a counterexample to the observation-only join. One of
two possible callers disappears from the checker output. All remaining
calls agree, but the missing site has no evidence. At c760e887 every
syntactically feasible direct call must have a literal block and one
typed observation reaching just the wrapper. A positional lower bound
can exclude a short call only when no splat or forwarding can supply
more arguments. Counting keywords in the upper bound is conservative.
This does not prove discovery of reflective callers or rule out an
exception at an excluded site.

A second question concerns the history of the fixed point. If an input
is removed or replaced, dependent parameter and result decisions can
survive one or more rounds. Snapshot equality alone cannot certify
their independence. Disable the entire relay for the remaining rounds,
clear the core premise cache and rebuild decisions from the skeleton.
Keep the original round budget and the conservative cap fallback.
Pure additions leave earlier support intact under the same assumptions.

A forked CLI regression injects one input, withdraws it on round two
and offers it again if the candidate remains. At c760e887 the candidate
survives rounds three and four. With the restart there are zero candidates
on round three, no injected block type and an independently recovered
Integer result. This tests the transition, not real dispatch. The
eight focused tests pass with 116 assertions. No application coverage
gain is claimed. Verify should check whether other persistent checker
state can carry withdrawn evidence across a skeleton rewrite. Measure
should compare cache-warm and cold runs before any promotion.

## Making conditional signatures visible

The private wrapper can still return untyped when its block input
changes. Result-only annotations miss that case and miss inferred
parameters on callers. While block inputs are active, mark the
wrapper and methods with inferred parameters or results in the
ordinary method writer with `%a{hypothesis: H_yield}`. This is a
run-wide precaution. It can include independent decisions and does
not certify individual dependency paths, instance variables or
specialized emitters. The cached block input map determines the same
annotation during a fresh render. Clearing the map removes it.

The Shop fixture renders the same bytes through both writer paths,
parses with RBS and loses both annotations after withdrawal. Nine
tests passed with 124 assertions. Expected declaration gain is zero.
The purpose is to prevent an experimental type from appearing
unconditional while its producer and dispatch assumptions remain open.

## Super can discard a caller block

A private ancestor can be reached through an override that supplies
a different block or explicitly passes &nil. The direct call inventory
missed this edge at 9ab99c34. Exclude same-name methods containing
explicit or forwarding super, conservatively including unrelated
owners. An unrelated method name can still call super. The regression
failed before the change. All nine tests now pass with 131 assertions.
Campfire 8a58768a still has one candidate and two direct block sites
in the static screen. No application-level gain is inferred from that
count. Reflective entry and changes after boot remain unresolved.

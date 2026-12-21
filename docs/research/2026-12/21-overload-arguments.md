# When an unknown argument selects a result passed to another call

## Reproduction

On 50a6797a a plain gem with body inference enabled, no application
RBS and no collection has a public method taking an unknown flag.
It calls a private identity method with the following value.

```ruby
def relay(flag) = sink(Integer("bad", exception: flag))
private def sink(value) = value
```

Ruby returns nil for relay(false). Both Scarp and Steep emitted Integer
for the sink parameter and return. Both frozen checks without a baseline
reported zero diagnostics. The enclosing result had already been held.
This shows why the result guard is insufficient for interprocedural
inference. An independent control using Integer("1") returns 1.

## Experiment

Track source locations of calls whose result may depend on an unknown
overload choice. Follow the existing argument value traversal through
nested calls and local assignments. A hit withdraws the receiving
argument before the next parameter decision. Recompute every round.
For the example, both checkers now withhold the parameter and result
while retaining Integer in the control. The intended delta is minus
two incorrect slots. This is a local correction, not a coverage gain.

Steep can check reachable overloads for disagreement. Scarp's calls
document does not list their alternatives. The conservative screen
can lose a valid result from a single-signature call with an unknown
input. Line and selector collisions can also withdraw a safe candidate.
Keyword packets currently share a hold. This experiment does not
establish completeness across aliasing, splats, generated calls or
mutable stores. Compare lost candidates before adoption. No proof or
independent verification is claimed.

## Multiple assignment

Independent testing found a remaining counterexample on a882c7fa.
For `a, b = Integer("bad", exception: flag), 2` the local write for a
has no value child. With flag false the identity sink returns nil.
Walk up the multiple assignment targets and follow the entire right
side. This may hold a safe sibling. It does not require a one-to-one
match between targets and elements after destructuring. The regression
suite passed 18 assertions in each checker mode including actual Ruby
values, generated signatures and frozen checks.

On a separate partial Campfire final-input replay, 87 exact call matches
were changed by a882c7fa and typed parameter decisions fell from 24 to
23. A separate experiment recovered the lost decision by accepting a
matching prior own-method result. That experiment is excluded. Equality
with the previous round does not establish an independent derivation
in a cycle. This replay cannot measure the converged result.

## Contextual keyword splats

Both checkers on 32b699ff still gave the private identity method
Integer for a caller passing `Integer("bad", **{ exception: flag })`.
The flag has no known type, and false returns nil. The raw Scarp
0.3.3 call document gives the keyword splat type
`{ :exception => true }`. That is already the overload's expectation.
Inspect the source of a keyword expansion before accepting a result
used as another argument. Hold that call unless the expansion consists
of a literal hash with symbol keys and scalar literal values.
The control with an explicit false flag preserves Integer or nil.
A computed expansion can be safe too, so this guard can withdraw
valid types. It does not resolve applicability of arbitrary overloads.

The direct return of the same conversion remained Integer on Steep
after the initial argument correction, while Scarp withheld it.
Treat an inline keyword splat containing a computed value as an
uncertain argument for Steep's existing overload agreement check.
The same literal control still gives Integer or nil. OA5 checks
private argument transfer and OA6 checks the direct result.

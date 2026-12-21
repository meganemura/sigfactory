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

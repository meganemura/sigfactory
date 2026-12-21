# When a block input unlocks additional returns

The question is whether a private yield relay can provide enough
information for further body inference once independent replacement
checks are narrowed. Count actual declarations after convergence.
A method is keyed by owner, side and name. For a parameter compare the
owner, method and parameter. Compare values as well as key sets.

## Local evidence

Use separate copies of Campfire 8a58768a with the same boot inputs,
body inference, Ruby 3.4 and scarp. Run bundle exec sigfactory rbs,
stats --frozen --json and check --json --no-baseline --frozen.
Read the same app and lib outline for the declaration denominators.
The two independent switches are SIGFACTORY_LOOKUP_PREMISE and
SIGFACTORY_YIELD_INPUT. Each is enabled by 1. This is a partial sample.
The control includes body inference. Neither switch is a default.

| Setting | Commit | Returns /888 | Params /484 | Fields /151 | Total /1523 | Calls /5254 | Error calls | Rounds |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Control | 84490c9e | 30 | 12 | 24 | 66 | 3277 | 67 | 3 |
| Lookup | 513340ab | 169 | 18 | 26 | 213 | 3321 | 85 | 6 |
| Relay | 820338ee | 30 | 18 | 24 | 72 | 3286 | 67 | 5 |
| Both | 0a7786af | 175 | 24 | 26 | 225 | 3330 | 85 | 7 |

The two individual gains are 147 and 6 slots. Their sets of six
additional parameters are disjoint. The joint run retained their
values and added six further return decisions, four booleans and two
nullable strings. The combined gain was 159 slots, from 4.33% to
14.77%. Only one RBS file changed between lookup alone and both.
One new parameter is a Hash with an unknown value type. These figures
count outer types. The control and relay each reported 97 diagnostics.
Lookup and both each reported 114, with 18 new NoMethod errors and one
fewer warning relative to control. Each comparison includes one
interrupted file. No false finding count or ordinary main improvement
has been established.

## Conditions and next checks

A typed outer block is conditional on the actual producer, invocation
and dispatch. The two companion notes document the caller guards,
unknown module effects and target identity requirements. A late
replacement or an unseen caller can invalidate several downstream
types at once. Keep both experiments off. Investigate the 18 errors
before any promotion. Check target stability across rounds against
MixinFootprint and YieldRelay with independent runtime observations.

A separate regression at 12519fed covers the round limit. A block input
can vanish while both recent parameter snapshots still agree. When a
relay participated and the run fails to converge, discard inferred
decisions conservatively, including unrelated ones. The measured runs
converged before that limit. The regression is a local test, separate
from the application results above.

## Mandatory caller replay

At ee8d5b4c the source inventory is independent of the checker's
observations. Require a unique typed row reaching the wrapper for
each candidate. An omitted row, an error or a changed target now
withdraws support. Replay the same Campfire sample twice, once via
the ordinary CLI with both switches and once preloading Verify's
verification/metrics/relay_rounds.rb from 692be66b. Both RBS trees
match 0a7786af byte for byte. The plain frozen stats still report
175/888 returns and 3330/5254 typed calls with 85 error calls.
No verification evidence was loaded.

All seven instrumented rounds saw two source keys, two observations,
two typed sites and one block input. The six adjacent comparisons
agreed on input and caller rows, including receiver and reached target.
This supports reproducibility on the observed paths only. It cannot
establish caller completeness or runtime method identity.

Of the earlier 18 additional NoMethod diagnostics, 14 involve a lookup
that can return nil on empty data and four involve repeated nullable
reads. A prior guard does not establish that a later read is stable.
False findings remain unadjudicated.

The later combined branch 932834b8 includes super exclusions, restart
on withdrawal and hypothesis annotations. Its 50 local tests passed
with 700 assertions. The application replay above predates those changes.

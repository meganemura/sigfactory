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

# How many controller results depend on render?

The historical respond_to gain may depend on render options for which
the current contract deliberately leaves the result unknown. At 5fb91ca8
run this source census from the root with the pinned submodules.

```sh
bundle exec ruby verification/metrics/format_candidates.rb verification/targets/{lobsters,codetriage,campfire,writebook}
```

Count controller definitions ending in an implicit respond_to block.
Keep plain html, json and rss registrations with one collector and no
explicit arm parameters. Reject indirect registration such as
`f.instance_exec { html { 42 }; "x" }`. The collector returns 42 for
HTML while the outer block ends in a string. Count a definition once
if any nested render uses json, stream, inline, js, xml or a keyword
splat. These spellings trigger a review of the fallback overload in
[controller renders](../../../verification/contracts/gems/actionpack/controller_renders/README.md).

| Pin | Other shape | Fallback syntax | Other render | No render |
|---|---:|---:|---:|---:|
| Lobsters 264d5897 | 2 | 22 | 4 | 0 |
| CodeTriage b1041cb9 | 1 | 2 | 0 | 0 |
| Campfire 8a58768a | 1 | 0 | 2 | 0 |
| Writebook 45422f2d | 4 | 4 | 1 | 6 |

Of 41 plain candidates, 28 have a fallback marker. A render may be
intermediate, unreachable or dispatched elsewhere. Other renders may
also lack a typed overload. Some definitions may already be typed.
The census makes no change to RBS and predicts no exact slot delta.
Inspect renderer selection before expanding the collector rule.
ControllerResponses.lean covers selection from registered arms.
Establishing the actual registrations and each renderer's return
remains necessary.

## Guard experiment

With SIGFACTORY_RESPOND_TO disabled the output is unchanged.
In the experiment, require a direct registration without arguments
(html, json, rss or any), reject assignments to the collector and
reject collector references inside arms. This prevents the instance_exec
counterexample above. A bare format and an explicit nil both contribute
nil. A rejected method contributes no result.

Replay all 49 terminal blocks using Steep's parser and FormatArms.type.
Supply the MimeResponds declaration for the terminal call only and
untyped for every other call. The control at da81d386 returned the nil
type four times in Writebook. The guard keeps two and withdraws two.
The other 45 methods remain unresolved. This replay assumes dispatch
and measures neither emitted RBS nor a gain in coverage.

FormatOutput.normal at 9218283c covers a subset of registrations.
It does not certify RSS or arbitrary arm bodies. FormatPrefix.prefix_frame
at 740aaab0 also needs evidence about the right-hand side of each
assignment, request state and hooks. Keep the switch off by default.

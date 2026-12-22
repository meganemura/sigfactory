# A forwarded argument list can contain two selectors

On 872956b4, the first selector in public_send(*args) or public_send(...)
can be send, and the second can name a private method. A direct call with
an integer therefore does not establish the input type when the forwarded
call supplies a string. The public visibility check only applies to send.

Before changing the rule, I parsed all app and lib Ruby files with Prism
and counted calls to send, __send__, public_send, try and try! with either
a SplatNode or ForwardingArgumentsNode in the first argument position.
No file failed to parse.

| Snapshot | Files | Calls | Leading packs |
| --- | ---: | ---: | ---: |
| Lobsters 264d589 | 139 | 27 | 0 |
| CodeTriage b1041cb | 70 | 11 | 0 |
| Campfire 8a58768 | 190 | 1 | 0 |
| Writebook 45422f2 | 117 | 11 | 0 |

This predicts no change from these files. The hold is global when it
fires, so other projects may lose unrelated parameter types. A splat
after an ordinary literal selector does not introduce a relay. A keyword
splat alone cannot supply two positional selectors. The existing checks
for computed names and literal chains still apply.

Reproduce with body inference and no experiment switches using
`bundle exec bin/probe -j2 --base 872956b4 test/probes/send-relay/cases.rb`.

## Replacement effects

The parameter veto alone still lets an argument pack replace a method
whose return does not depend on any parameters. In the two synthetic
effects cases at c3419e00, the original method returns 1. A forwarded
class_eval replaces it with a method returning a string. Scarp retained
Integer in both cases. No source provided by an application is evaluated
by the inference rule.

Record an unknown replacement before applying receiver restrictions.
Even instance_eval on an object can reopen a separate class in a string.
The rule covers the three direct send names. A known ordinary first
selector followed by a splat does not trigger this hold. The four source
inventories above contain no newly affected direct calls.

Run the isolated comparison with
`bundle exec bin/probe -j2 --base c3419e00 test/probes/send-relay/effects_cases.rb`.

The parameter comparison against 872956b4 changed four of ten rows
from Integer contradicting a string to untyped. The separate replacement
comparison against c3419e00 changed all four rows likewise. Both checkers
agreed in both comparisons. Neither focused comparison added a hole or
error. These are four Ruby examples checked twice. The focused parameter
and replacement suites passed 38 tests with 453 assertions and 34 tests
with 518 assertions respectively. Scarp and Steep accepted both modules.

## Forwarded instance variable writes

An object initialized with @item = 1 can run public_send(...) with
:instance_variable_set, :@item and a string. The prior replacement
screen protects method bodies but 6c1c42b1 still emitted @item: ::Integer.
Treat forwarding like a splat when counting potential variable writes.
This also covers send(name, ...) with a computed selector. Zero of the
50 calls above had forwarding in any position.

The direct variable probe originally reported a hole on both checkers.
When a variable is withheld the probe reports a missing declaration as an
error. A separate Scarp init and rbs replay confirmed the incorrect
declaration disappears and results.json records the unknown write.
The unit regression checks this decision directly. Use Q#get for a
comparable end-to-end probe with a declaration on both sides.

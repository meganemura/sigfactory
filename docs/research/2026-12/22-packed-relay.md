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

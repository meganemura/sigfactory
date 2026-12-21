# Independent terminal calls

Base f0e3571a. Scarp 0.3.3 can mark an entire body chosen_by_untyped
when an earlier overload received an unknown argument. Test whether
the last send has a separate type derivation. Enable types_from_bodies
and SIGFACTORY_TERMINAL_CALL=1 with Scarp. Defaults stay unchanged.

Require a sequential body without explicit exits, nested definitions,
blocks or exception handlers. The last expression must call implicit
self with scalar literal inputs. Match one typed call by name and
full span with one declaration, matching argument counts and keyword
labels, no splats, typed arguments and the same result as the body.
Do not release local holds. Calls through a local can carry the earlier
choice. A missing call or ambiguous location supplies no evidence.

Assume stable dispatch and a contract that covers the state after
earlier side effects. No claim is made that rendering returns String
in general. A renderer override or changed handler can invalidate
the underlying contract. A call with an unknown keyword still fails
this guard even if an overload accepts untyped.

Run bundle exec ruby -Itest test/terminal_call_test.rb. Off/on/off
recovers one synthetic Integer return and loses it again. The local
dependency and early return remain unknown. The reported 40 Lobsters
and 13 Writebook flagged bodies are an upper bound before these
filters. Compare baseline, this switch, renderer contracts and both
on matching revisions before estimating a target gain.

Replaying the saved Campfire 8a58768a Scarp document through
ScarpProject#results yields 849 rows per arm, 29 flagged entries
in the input and zero changed body types. This replay has neither
the proposed renderer contract nor a fresh lookup pass.

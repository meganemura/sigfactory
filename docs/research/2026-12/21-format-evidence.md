# Evidence for calls that end a format arm

Base 1fa64745. A single method declaration name does not establish
which overload supplied its return type. In the diagnostic fixture a
String keyword returns String, with an untyped fallback. Scarp reports
String for the direct unknown input, an expanded hash containing that
input, and the literal control. Before this guard, SIGFACTORY_RESPOND_TO
accepted all three results. The explicit fixture RBS models the overload
boundary and is not required of applications.

Run bundle exec ruby -Itest -rformat_evidence_test test/format_arms_test.rb.
The two uncertain results now remain untyped. The literal control still
gives String. The outer respond_to method itself has an untyped result
and Scarp can mark it untyped_branch even for the control. Reconstruct
only an absent body type from independent arms, never a discarded
concrete body or an overload marked chosen_by_untyped.

Require one exact source span and checker record per call used as
evidence, one declaration, direct implicit receiver and scalar literal
arguments with complete keyword labels. Discard expansions, computed
inputs, missing records and uncertain calls. The source shape is
essential because a contextual keyword type may match the chosen
overload even when the input expression has no independent type.

This guard does not prove the renderer, encoder, MIME identities or
collector dispatch. The research negotiation model requires all of
these assumptions. The conservative syntax subset loses valid nonliteral
inputs. A broader rule needs pre-overload evidence or agreement across
every reachable overload, including the fallback.

The focused suite passed 15 tests and 49 assertions, including rejection
of a duplicated checker span. Targeted Steep passed. Replaying 849 saved
Campfire rows (8a58768a) changed none. These checks measure the guard
alone, with no new renderer contract or default coverage gain.

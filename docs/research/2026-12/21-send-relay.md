# Visibility and arity apply one dispatch at a time

On 688acc43, run bundle exec bin/probe -j2 test/probes/send-relay/cases.rb
with body inference and no research switches. The only direct call to a
private identity method passes 1. A second entry uses public_send with
the literal selector :send, a computed selector and a String. The
public visibility check applies to send. The inner send then reaches
the private method with one argument. Scarp and Steep both produced
Integer for a result that was a String. Both fully computed controls
already remained untyped due to a separate redefinition check.

Walk literal dispatch chains in the source. A final ordinary literal
selector already enters the name inventory and keeps that name open.
If a subsequent selector is computed, forwarded or splatted, record a
relay. Also hold indirect method acquisition, since invocation can
supply different arguments later. Neither public visibility of the
first method nor the outer call's positional count excludes the final
callee. Apply the hold before experimental arity filtering.

The conservative hold covers all candidate parameters in the analysis
when the destination receiver is unresolved. This can cost precision
in unrelated classes. A narrower rule needs stable intermediate
dispatch and receiver evidence. This change does not certify computed
first selectors, aliasing, method_missing or arbitrary wrappers.
See verification candidate 6 for the separate direct-send question.

The focused probe now yields untyped on both checkers, removing two
incorrect results. The parameter suite passed 37 tests and 389
assertions, including ordinary selectors and nested literal controls.
Counting Parameters.names_in entries with how equal to relay in app
and lib found zero in Lobsters (139 Ruby files), CodeTriage (70),
Campfire (190) and Writebook (117). This is a syntax inventory, not a
coverage measurement. No additional typed slots are expected.

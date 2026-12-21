# Independent keyword evidence across two holds

Measure observed five missing CodeTriage parameters on a882c7fa relative
to 50a6797a. One call has a string literal beside two computed keywords.
A single resolved method name in Scarp 0.3.3 is insufficient evidence
of a unique signature. Its method_decls lists each name once. Instead,
test the hypothesis that an independent literal can survive two vetoes.

Base a1451a64 protects private arguments from an overload selected by
an unknown input. Keep that protection. With types_from_bodies enabled,
the first switch SIGFACTORY_SIBLING_KEYWORDS allows an explicit literal
beside a held result, pooling unsafe slots by selector and line. A spread
or computed key keeps the packet intact and held. A second veto can
erase even the literal when a local on the line cannot be followed.
SIGFACTORY_HELD_STRINGS retains only an existing ::String on a plain
literal at one typed call matching all labels, without a spread.
Neither switch is enabled by default.

Run test/relay_overload_test.rb with bundle exec ruby -Itest under each
SIGFACTORY_CHECKER (scarp and steep). The fixture changes the two flags
in the same project, regenerates signatures, reads the RBS AST and runs
a frozen check. Each sink returns its label. The uncertain input must
remain untyped. The spread case is a negative control. The assumption
that the observed caller set and the checker-to-source mapping suffice
still needs independent inspection. Keep the experiment separate from
the safety fix. Before integration, consolidate the source scan with
the boolean experiment at 152f9bde and measure parsing cost.

Scarp 0.3.3 synthetic replay, two private methods with one literal and
one unsafe keyword each. The table counts the typed labels and returns.

| Sibling keywords | Held strings | Labels / 2 | Returns / 2 |
| --- | --- | --- | --- |
| off | off | 0 | 0 |
| on | off | 1 | 1 |
| off | on | 0 | 0 |
| on | on | 2 | 2 |
| off | off again | 0 | 0 |

The indirect case needs both rules. All unsafe inputs remain untyped.
The count of additional typed slots attributable to interaction alone
is two. These are fixture slots only. No default or target gain is
claimed. CodeTriage needs a matched replay before estimating downstream
effects on width_of and its other caller.

Steep reproduced the same table. Each checker passed 130 assertions
including the frozen checks on a stable checkout. An earlier Steep
attempt exited 2 at the final frozen check during a source edit. The
workspace digest includes library source. The rerun captured diagnostic
output on failure and completed without edits. Parameter tests passed
37 cases and 365 assertions. Focused static checks passed.

## Exact call sites after review

Verify's SiblingEntry.literal/entry (795ee8ad) and SiblingFormal.retained
(db13111b) require unique labels and an exact site. In the initial
experiment the first switch used line and selector pooling and retained
several literal kinds. A pair of calls with the same name on a single
line therefore lacked the site evidence needed for this proof, even
when both labels were strings. Use the second switch's unique-site
check at both holds. Retain only a checker-confirmed ::String with a
plain string literal, explicit distinct symbol keys and matching packet.
Two calls sharing a line and selector are now a negative control.

The formal model also assumes successful binding, stable dispatch,
complete callers and constant defaults without a keyword rest or hash
conversion. These source checks do not establish those premises or
exclude a later default overwriting a parameter. Keep the rule off.

Both checkers retained the table above and passed 135 assertions each.
The focused Steep check of Project also passed.

# Propagation from omitted scalar keywords

Base f0e3571a. An explicit witness is unnecessary when every observed
call omits a keyword and the unique applicable definition binds it
to the same literal. Test SIGFACTORY_SCALAR_DEFAULTS=1 with
types_from_bodies enabled. Neither setting is promoted.

Require an exact private instance definition, no alternative callers
in the receiver hierarchy, no forwarders, no replacement reason, and
an ordered match of all keyword names and kinds. Only string and
integer literal defaults are accepted. Reject the entire default
evidence when a later expression could rebind an earlier keyword,
as in def pack(label: "box", size: (label = 1)). An explicitly
supplied unknown is never replaced. Existing caller checks still
apply. Completeness of callers, the checker argument inventory and
stable dispatch are assumptions. No proof of these is claimed.

Run bundle exec ruby -Itest -rscalar_defaults_test test/parameters_test.rb
under SIGFACTORY_CHECKER=scarp and steep. In the CLI fixture three
optional parameters and the returned label become typed, then revert
when disabled. Frozen checks pass. A computed default and an unknown
explicit caller remain negative controls.

Local extraction from CodeTriage b1041cb, without Rails. Copy the
private make_shield, escapeXml and width_of definitions verbatim into
a plain BadgesController. Use the original make_shield call as the
sole statement of show(count, repo). Generate twice with Scarp.
color_a moves to String and logo_width and logo_padding to Integer.
The method and the simplified wrapper gain String results. The real
show has a different tail, so neither result should be extrapolated
to the application. Explicit color_b and count stay untyped. The
app/lib replacement scan found no veto for that private definition.
Request a matched application comparison for the three parameters.

# Literal keyword defaults in parameter inference

The partial Campfire 8a58768a replay with body inference and scarp
has one private parameter refused because a call omits a keyword.
With NEW_SHAPE there are additional omissions in constructors. A
nullable text input might propagate into storage and a reader, but
the constructor experiment has separate open dispatch assumptions.

On c8958320, enable SIGFACTORY_KEYWORD_DEFAULT=1 with body inference.
Keep other experiments off. Compare generated declarations with the
same files, Ruby 3.4 and partial Rails test boot. The baseline has
30/888 returns, 12/484 parameters and 24/151 ivars. Expect at most
one direct additional parameter in this isolated comparison.

Keep the existing reachability and argument checks. For a single
owner with an own instance definition, require one occurrence of
the selector and keyword pair in the parsed inventory. When a caller
omits that keyword, include nil or bool for a literal nil, true or
false default. Require at least one explicit caller. Do not evaluate
Ruby or infer a contract from the default alone. A computed default,
spread, untyped argument or repeated keyword definition prevents the
new inference. A dynamic replacement outside this inventory can
invalidate the source match. The experiment assumes closed calls and
stable lookup and stays off. Verify was asked about omission semantics
on sigfactory-1552. No constructor guard is relaxed.

The focused parameter suite passed 37 tests and 363 assertions.
Application comparison and independent checks remain pending.

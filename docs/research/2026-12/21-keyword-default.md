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

## Partial application replay

Body inference on, all other research flags off, partial test boot.
The off replay used the enum dependency branch with its experiment
disabled. The on replay used 14e77ff3. Measure independently reproduced
the change on 97c6a93b. This is a local comparison across revisions.
A same-commit pair remains necessary for integration.

The generated private method changed from `?reconnect: untyped` to
`?reconnect: bool`. Its explicit call passes true and the omitted
keyword defaults to false. No other parameter changed. Source returns
stayed 30/888 and ivars 24/151. Parameters rose from 12 to 13 of 484
(2.48% to 2.69%). Total moved from 66 to 67 of 1523 (4.33% to 4.40%).
There is no default configuration gain.

Use verification/targets/declaration_coverage.rb (blob 98bc2612) on
the same Ruby files for both RBS directories. From the application
root after loading that file, run

```ruby
files = Dir.glob("{app,lib}/**/*.rb").to_h { |p| [p, File.read(p)] }
counter = DeclarationCoverage.new(files)
p counter.measure(Dir.glob("sig/sigfactory/**/*.rbs").map { |p| File.read(p) })
```

The internal results.json lists decisions for the inference engine.
These were 3/946 methods, 12 to 13 of 255 parameters and 30/252
variables. The declaration counter inventories source positions and
matches generated RBS, including signatures supplied outside those
decisions. Use only that inventory for the source percentages above.

Typed calls stayed at 3277/5254 (62.37%) with 67 error calls.

## Fixed point control

Run test/keyword_default_flow_test.rb with SIGFACTORY_CHECKER set to
scarp and steep separately. Both runs passed 23 assertions. The
isolated plain Ruby fixture omits text or supplies a String. With
body inference enabled, the experiment types the keyword, the ivar
and its reader with String and nil. Generated RBS parses and the
frozen check exits successfully. Turning the experiment off again
in the same directory restores the three unresolved positions.
These are fixture gains only.

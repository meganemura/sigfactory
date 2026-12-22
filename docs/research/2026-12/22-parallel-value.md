# A parallel assignment also supplies a value

On d9bd12a6 with body inference, run the cases in
test/probes/overload-arguments/parallel_value_cases.rb with bin/probe.
Consider a private identity method called from a public method with
an unknown flag.

```ruby
def run(flag) = keep((a, b = Integer("bad", exception: flag)))
```

For false the conversion returns nil. Ruby returns the original right
side as the value of the assignment expression. The earlier guard
walked the right side when following a read of a target like a. No
target read occurs here. The emitted parameter was Integer in a
Scarp CLI regression test. Treat the right side as a dependency of
the expression itself, including through a local or an index read.
This preserves the existing whole-packet hold for target reads and
makes no new claim about destructuring, aliasing or overload choice.

In four text-only snapshots a Prism walk of 480 Ruby files found
59 multiple assignments, each directly inside a statements node.
This inventory does not rule out expression use through a surrounding
block or parenthesis. No gain in typed parameters is projected.

The extended relay_overload_test.rb passed 33 assertions on each of
Scarp and Steep with body inference enabled, including frozen checks.
Both held the uncertain parameters and results. The known conversion
still produced Integer. With Scarp the same test failed before the fix
at the parameter assertion for the single right-hand expression.

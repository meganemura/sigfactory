# Stable selectors in captured macro arguments

## Hypothesis

In a 112-file Writebook source replay on 55b48678 with body inference,
65 of 70 parameter decisions initially cite one computed send. These
are blocked decisions. They may encounter another refusal once this
one is removed. Test the existing SIGFACTORY_MACRO_SENDS experiment
after restricting the evidence it accepts.

## Counterexamples

In a Ruby 3.4.10 file with mutable string literals, the following
method calls later. The previous experiment recorded only early.

```ruby
class Example
  def self.install(k)
    define_method(:run) { send(k) }
    k.replace("later")
  end
  install "early"
  def later = 9
end
```

A captured argument must be a literal symbol at every observed call.
A keyword needs a unique literal key and no computed keys that could
overwrite it. Refuse a source inventory with a parse error. Preserve
the existing single-definition, binding and local-write checks.

The parameter pass replaces dynamic names by file and line. A second
operation such as try(other) on a line containing send(k) needs its
own evidence. Both macro and attachment readers now use the same
selector list as the parameter pass and refuse a mixed unresolved
line. Two resolved sends on one line still contribute their union.

## Limits

The closed inventory of calls, native dispatch, no external macro
invocations and stable definitions are assumptions. Verify was asked
to review the capture premise on sigfactory-1552. Keep the experiment
disabled. Independent review and real Rails measurements belong to
Measure.

## Local replay

Copy the same source tree into lib under a minimal gemspec with the
generated Steepfile. Use Ruby 3.4.10, scarp, types_from_bodies enabled
and fresh output directories. Toggle only SIGFACTORY_MACRO_SENDS
between 0 and 1. Run sigfactory rbs, stats --frozen --json and check
--json --no-baseline --frozen. This source-only replay lacks Rails
boot evidence. Its unresolved framework calls limit interpretation.

On 92142a47 both source-only runs emitted identical RBS. The 65
refusals at the macro were replaced by another barrier involving
attachment names. Parameter decisions with a type stayed at 0/70.
The CLI counted 56/526 typed method returns and 840/3216 typed calls
with 1081 error calls in both runs. All 1227 diagnostics matched by
path, position, id and severity. The final line guard retained the
three symbol targets and produced the same enabled signatures.

Next compare the same macro switch with SIGFACTORY_ATTACHMENT_SENDS=1
fixed on both sides, using a partial Rails test boot and the shipped
attachment contract. The plain replay has no such evidence.

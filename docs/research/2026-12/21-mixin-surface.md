# Unknown include targets in dispatcher analysis

## Question

Can the dispatcher check preserve known selector sets without deciding
which class runs a deferred include? An implicit include in a load hook
previously made every unrelated prepend a possible definition of send.

## Experiment

Set SIGFACTORY_MIXIN_SURFACE=1 with SIGFACTORY_MACRO_SENDS=1 and
SIGFACTORY_ATTACHMENT_SENDS=1. Leave the new switch off normally.
Only the dispatcher's definition inventory uses this analysis. The
ordinary definition cache and all other users retain the stricter rule.

For a bare include with one written module constant outside lexical
class or module nesting, add the module to every candidate prepend.
Take the transitive closure over existing mixins, including the original
candidate. Any possible dispatcher definition still blocks inference.
Missing modules, constant assignments, ambiguous module arguments and
other unbounded mixers remain reasons to stop. No assumption about
the particular name passed to on_load is necessary.

This is a conditional experiment. It assumes stable constant identities,
a complete definition inventory, and inclusion hooks adding no methods
beyond the listed contributions. ActiveSupport::Concern can add
dependencies or execute callbacks. Its effective append_features needs
a separate contract. The experiment cannot justify default promotion.

## Reproduction

Run test/redefined_test.rb. It switches the same source off, on and
off again, checks an unrelated hook name, and refuses an unknown module,
a nested dispatcher, a reassigned constant and a second dynamic mixin.
The focused suite passed 37 tests and 562 assertions.

With all 117 app and lib files and the partial Writebook boot, use
Workspace#unrecorded to supply non-record owners and the six attachment
names in the expansion. The previous dispatcher gate admitted neither
source. The experiment retains three selector targets on two lines
and six attachment keys on one line. These counts measure eligibility.

## Earlier comparison

Writebook 55b7c89f, partial test boot, Ruby 3.4.10 and scarp. Body
inference enabled on both sides. Compare the saved body baseline
and 6fca2452 with both macro and attachment rules on, before the
dispatcher guard. DeclarationCoverage on the same 117 files found
171/544 returns, 0/55 ivars and 0 to 11/265 parameters, or 171 to
182/864 overall (19.79% to 21.06%). Four rounds produced the enabled
RBS. Three inputs carry the checker's ten-arm URI union. Review
their practical usefulness separately. Typed calls changed from
2416 to 2439/3322 and error calls from 34 to 35. This comparison
crosses generator revisions. Error calls are not false findings.
Do not attribute this delta to the new switch. Same-revision
comparisons and independent checks remain pending.

## Reflection veto

Source evidence alone does not constrain additional methods installed
at boot. Require a matching module in Facts for each implicit include.
Refuse extra ancestors, singleton definitions, generated or gem methods,
and any observed definition of a send primitive. Only an empty extension
list or ActiveSupport::Concern is eligible. Concern is still a hypothesis.
A missing module now blocks the relaxation even with the switch enabled.

On the same 117-file inventory and saved Rails boot facts the guarded
reader still accepts three macro selectors and six attachment keys.
The source tests passed 564 assertions and the focused workspace
snapshot test passed 18. These are guard checks, not application gains.

The e4d32b47 enabled replay completed four rounds and matched all
generated RBS files of the earlier enabled run byte for byte, with
11 inferred parameters. That replay predates the reflection veto.

## Same-revision macro comparison and overload selection

Both 6fca2452 runs now completed generation and stats with only
SIGFACTORY_MACRO_SENDS changing. SIGFACTORY_ATTACHMENT_SENDS and
body inference were enabled on both. The off files match the saved
body baseline. The on files match the e4d32b47 enabled replay.
This confirms the 11 parameter and 23 typed-call gains for the
6fca2452 experiment and the additional error call. It does not
measure a default change.

A standalone scarp 0.3.3 reproduction uses the following signatures.

```rbs
class Inputs
  def []: (:id | "id") -> ::String
        | (untyped key) -> untyped
end
class Sample
  def params: () -> Inputs
  def ids: (untyped key) -> untyped
end
```

```ruby
class Sample
  def ids(key)
    Array(params[key]).map(&:to_i)
  end
end
```

Run scarp check --format=json --calls with a Steepfile reading
lib and sig. Change only the type of key on Sample#ids.
With untyped the checker selects the first overload, infers
[::String] for Array and reports four typed calls. With Symbol
or :a | :b it selects the fallback, infers [] for Array and
classifies map as an error call with a BlockTypeMismatch warning.
A Ruby control using a hash with id "3", a ["5", "6"] and b nil
returns [3], [5, 6] and [] respectively. The first overload does
not establish the type of arbitrary keys. Neither a narrower symbol
union nor reverting to untyped resolves this underlying mismatch.

Capturing the call inventory supplied to Stats.call_coverage in both
original frozen workspaces confirmed 24 untyped calls becoming typed
and one typed map becoming an error call. All other locations retained
their classifications. The raw diagnostic delta is one new warning
at the block argument, with zero new error-severity diagnostics. The
receiver transitions match the standalone control above. Keep the
warning visible pending independent review.

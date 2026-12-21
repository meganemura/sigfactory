# Feeding generated enum scopes into named scope inference

## Question and evidence

A scope whose body calls a positive enum scope before chaining a query
can be left untyped even when the generated enum scope itself has a
relation type. Reflection removes enum names from ordinary scope
readings to avoid duplicate declarations. That also removes a possible
seed from the dependency fixed point.

In the local Campfire 8a58768a sample on 5c4ffa81, 48 unresolved
initializer parameters share a first blocking new call on a named
scope. That count is a diagnostic attribution. More open calls or
missing argument evidence can still prevent any parameter gain.

## Conditional rule

Start from main c8958320. With SIGFACTORY_ENUM_DEPENDENCIES=1, seed
a missing local dependency only when the model owns the live public
method and the method equals the one recorded immediately after
Rails installed the scope. Require the wrapper in the loaded Active
Record named scope implementation, a recorded positive enum lambda
at the expected source line in the same gem and no scope extension.
The accepted lambda calls where with an attribute and its value.
Do not seed a name with an ordinary reading, a negative scope,
an inherited implementation, or a cross-model dependency. Keep
ordinary facts separate from the experimental cache and key the body
cache by the switch.

## Counterexample and local checks

Using the Campfire Rails bundle with an in-memory SQLite model, an
enum-generated active scope fed available and then recent. Neither
dependent was shown in the control. Both were shown with the option
and recent returned an ActiveRecord::Relation. A direct application
override removed the evidence.

An alias to another Rails scope returning String initially passed a
source-file check because both wrappers originate in named.rb.
Capturing the installed Method and checking equality rejected the
alias on replay. Two focused tests passed with 14 assertions including
source changes, a missing recording, aliasing, inherited dispatch,
extensions and switching the persisted facts cache both ways.

This remains experimental. File identity and an exact line do not
prove the entire implementation. Custom relation dispatch, a replaced
where, post-boot changes or a different execution context can break
the chain. Verify should assess the dependency step and its lookup
premises. Measure should check runtime scope results and cache
isolation. Compare local gem runs with body inference disabled first,
then evaluate parameter propagation separately. No application gain
is claimed from the SQLite fixture.

## Local Campfire experiment

Use partial Campfire 8a58768a on Ruby 3.4 with scarp and 5712175d
based on c8958320. Run bundle exec sigfactory rbs in separate copies
without previous facts or results, varying SIGFACTORY_ENUM_DEPENDENCIES
from 0 to 1 with types_from_bodies fixed within each pair. Compare
emitted app and lib declarations against the same source census.
Use stats --frozen --json and check --json --no-baseline --frozen
under the matching environment. These are local experimental results.

| Bodies | Enum seed | Returns /888 | Parameters /484 | Ivars /151 | Total /1523 |
| --- | --- | --- | --- | --- | --- |
| off | off | 27 | 0 | 0 | 27 |
| off | on | 27 | 0 | 0 | 27 |
| on | off | 30 | 12 | 24 | 66 |
| on | on | 30 | 12 | 26 | 68 |

With bodies off, one of 1,029 generated RBS files changed after
normalizing the facts path. Two dependent scopes gained eight
returns across the model and relation surfaces. Those generated
methods contribute no source declaration slots. Typed calls rose
from 3,269 to 3,280 of 5,254 with 34 error calls in each run.
Both checks gave the same 64 diagnostics by location, kind and
severity including one interruption. False findings remain unclassified.

With bodies on, four additional internal variables include two view
copies. Count the two controller ivars only. No prior decision lost
or changed its type. A previously unresolved construction through a
scope now resolves, but another computed receiver still blocks 48
initializer parameter decisions. This is a shared first obstacle,
not a forecast of 48 gains. Compare the existing argument shape
experiment and stricter construction checks separately.

## Constructor follow-up

Using the body-on enum run, select parameters whose method equals
initialize in .sigfactory/results.json. Build Assigned::Code once
from all app and lib Ruby texts. Calling built_by_new? for each owner
rejected all 54 slots, including the 48 sharing an unresolved call.
Building Code separately per file and testing a fresh unrelated
owner identified five independently blocking files, including loader
and mixin sites. Parameters.indirect_construction on each single-file
hash found two named block forwards and one computed public_send.
Its first reported site per file is a lower bound. The visible callers
use literal blocks and first or last selectors, but other callers are
not excluded. Resolving just the three sites cannot clear the stricter
construction condition.

A local Ruby check distinguished object state from parameter entry.
An ordinary Marshal round trip copied the existing array of observed
arguments. Adding the hooks below instead entered initialize with
a String after the visible Sample.new(1) supplied an Integer.

```ruby
class Sample
  def initialize(value)
    (@observed ||= []) << value
  end
  attr_reader :observed
end
sample = Sample.new(1)
raise unless Marshal.load(Marshal.dump(sample)).observed == [1]
class Sample
  def marshal_dump = nil
  def marshal_load(_) = initialize("hook")
end
raise unless Marshal.load(Marshal.dump(sample)).observed == ["hook"]
def entry(&block) = block.call(Sample, "selector")
raise unless entry(&:new).observed == ["selector"]
```

Keep both guards. Asked Verify on sigfactory-1552 to characterize
when a state restoration path can be excluded from parameter entry
without excluding it from ivar safety. No coverage attributed to this
census or the synthetic examples.

### Argument shape alone

With the enum seed and bodies held on, adding SIGFACTORY_NEW_SHAPE=1
raised emitted parameters from 12 to 14 of 484, ivars from 26 to 28
of 151 and returns from 30 to 31 of 888. The two inputs (Method and
String) propagated into nullable ivars and a nullable String reader.
The total rose from 68 to 73 of 1,523 in three rounds. No prior
decision changed or lost its type. Typed calls stayed at 3,288/5,254
and error calls increased from 67 to 68. Keep this experiment off.
A diagnostic review and the stricter construction pair are pending.

### Diagnostic isolation

For the body-enabled pair the enum seed increased typed calls from
3,277 to 3,288 of 5,254. Both runs had 67 error calls and 97 findings
(69 errors, 28 warnings, including one interruption) with matching
locations, kinds and severities. A checker type variable number differed.
Adding argument shape then introduced one NoMethod on call through
a nullable Method ivar after parallel assignment in initialize.
The ordinary assignment alone does not exclude constructor bypass.
Retain nil and seek independent receiver checks from Measure.

Verify's RestoreEntry model at 96a3de0d distinguishes restoration
from constructor entry. The application loader lacks the required
pinned input and closed dispatch evidence here. Other global blockers
also remain, so this model does not justify lifting the guard.

The stricter SIGFACTORY_INITIALIZE_ARGUMENTS pair produced identical
RBS trees with the enum seed enabled and bodies on (68/1,523).
It recovered none of the five shape-only gains. Do not attribute
those gains to the guarded rule.

## Guarded seed

The default extension counterexample in 21-default-scope-dispatch.md
also invalidated the dependency experiment. The old seed put active,
available and recent into the shown set even when all three returned
String. Veto any default scope before examining delegate methods.
Check the owner and gem source of all, where and _exec_scope on the
ordinary dispatch path without calling all or executing a scope.
Require the earlier identity check on the enum wrapper as well.

The same Active Record 8.1.4.1 SQLite replay retained all three shown
names for the plain class and none for the extended class. Remaining
uncertainties include association-specific receivers, ambient scopes,
post-reflection changes and overwritten delegation. The previous
Campfire delta is not evidence for the guarded branch. Keep it off.

## Scoped association replay

On e648d491 with the association guard from 484e929d, use the
association reproduction in 21-default-scope-dispatch.md with
available defined as a direct call to active. Enable the enum seed.
Both calls returned String on the extended collection and in ambient
class scoping. Reflect.model recorded grouped proxy. Rendering that
model through Signatures.of gave untyped on the class, collection
and association relation for both names. Both plain relation returns
were retained. Cross-model merge dependencies still require review.

# What gets a type after init?

A Rails query can receive a useful check even when the enclosing method
has an unknown result. How often does that happen? Measure the signatures
a user gets and count calls separately. A second hypothesis is that
reading method bodies will mostly help return types. It gives us no
general guarantee that all callers or writes are visible.

## Reproduction

The [Pages workflow](../../../.github/workflows/pages.yml) runs one
isolated job per submodule pin on Ubuntu with Ruby 3.4 and the test
database. It uses the preparation step of run.sh and gem_app.sh to add
the checkout to a disposable bundle and run init. The jobs reject
pre-existing signatures in sig, a collection configuration and a
pre-existing sigfactory configuration. Each job reads sig/sigfactory,
runs frozen stats and checks again without a baseline. Then it enables
only types_from_bodies, regenerates RBS and repeats the measurement.
The timestamp marks the start of sampling after init. The app pin fixes
the source. The preparation scripts adapt Ruby and Bundler versions and
database configuration for CI.

[PagesSample](../../../verification/targets/pages_sample.rb) retains the
first sample if the experiment fails. A stopped checker or incomplete
call inventory makes a sample partial. Diagnostic text stays out of the
report. A failed job can leave a gap. An absent measurement supplies no
zero. The page reads artifacts of the same run and keeps the existing
Targets history for the research charts. A change in environment or pin
requires a new comparison.

## Counting rules

[DeclarationCoverage](../../../verification/targets/declaration_coverage.rb)
keeps one Ruby inventory across both settings, including unmatched slots.

* Returns count distinct owner, side and method names from the outline
  of app and lib. As in stats, one overload with a top-level return
  other than untyped is enough. The job checks both counts against stats.
* Parameters count binding positions by kind and ordinal, with named
  keywords matched by name. Explicit block parameters and **nil are
  excluded. A reopening with a different shape or an overload with a
  different key set gives no parameter credit. Every matching overload
  must type the position. For example, (String) and (untyped) together
  give zero typed parameters.
* Instance variables count distinct owner and variable names among
  writes recognized by Assigned::Code in instance method definitions.
  A matching concrete declaration in the generated owner earns credit.
  Reflection, singleton state and read-only variables outside that
  inventory are limitations. Repeated writes contribute one position.
* Total divides the sum of typed slots by the sum of the three inventories.
  A type such as Array[untyped] has a known outer type. The metric says
  nothing about element precision, nil safety or proof status.
* Calls divide typed calls by the sum of typed, untyped and error calls
  from stats across the checked files. Diagnostics need separate review
  before they can count as false findings.

The [Shop proof](../../verified-rbs-generation.md) concerns supported
contract generation paths under its stated premises. No percentage here
implies a proof of the application, an exhaustive call graph or a safe
merge.

## Observations

The first [four-app build](https://github.com/meganemura/sigfactory/actions/runs/50730678019)
on 2ee28755 used the generator from 6d4a6b50. The library, lock and
app pins were unchanged through ecdcf53f. This compares two settings
on the same revision. The page itself adds no types. The counts below
are a research snapshot. Each dashboard build measures again.

| App and pin | Setting | Returns | Parameters | Ivars | Total | Calls |
|---|---|---:|---:|---:|---:|---:|
| Lobsters 264d5897 | Default | 7/843 | 0/415 | 0/225 | 7/1483 | 6552/9892 |
| | Bodies | 362/843 | 3/415 | 45/225 | 410/1483 | 6742/9892 |
| CodeTriage b1041cb9 | Default | 23/359 | 0/196 | 0/120 | 23/675 | 1328/2116 |
| | Bodies | 112/359 | 7/196 | 34/120 | 153/675 | 1411/2116 |
| Campfire 8a58768a | Default | 27/888 | 0/484 | 0/151 | 27/1523 | 3220/5254 |
| | Bodies | 30/888 | 12/484 | 19/151 | 61/1523 | 3228/5254 |
| Writebook 45422f2d | Default | 6/544 | 0/265 | 0/55 | 6/864 | 2330/3322 |
| | Bodies | 168/544 | 0/265 | 0/55 | 168/864 | 2398/3322 |

A separate local run using f4a0ad8b, Ruby 3.4.10, RBS 4.2.0,
Steep 2.1 and scarp 0.3.3 reproduced both default declaration totals
for Campfire and Writebook. It reported 3269 and 2345 typed calls,
respectively. Campfire was partial. With bodies it counted 66 and 171
typed declarations. Keep local and CI observations separate until we
isolate the cause. The follow-up build records tool versions and partial
flags alongside aggregate counts.

## Where evidence stops

A local diagnostic replay fixed one computed selector to each of two
literals in the definition analysis only. All 837 affected method
refusals moved to a prepend refusal. Neither replay changed a typed
decision, the observed diagnostic locations and severities, or call
coverage. The selector alone cannot establish which lookup path runs.
See the [verification catalog](../verification-catalog.md) for the
assumptions about module lookup and direct dispatch.

With body analysis enabled, parameter_callers classified 19 of 79
private parameter positions in one local inventory and 15 of 165 in
another as having typed arguments at all observed calls. This analysis
uses reflected facts and its own caller model. Its inventory differs
from the declarations above. A missed caller can invalidate the result.

As a cross-check, a local Writebook run with the experimental send
arity switch changed generated parameters from 0 to 11 of 265, taking
total coverage from 171 to 182 of 864. Three parameters had ten union
alternatives. A dispatcher override can change the argument count.
The [primitive send theorem](../../../verification/lean/PrimitiveSend.lean)
requires route evidence. Retain the default until that premise can be
checked and the added error call explained. Next compare argument
provenance for single-type candidates and test counterexamples with
forwarding, method objects and callbacks.

## Following an extra error call

A direct scarp replay with the caller analysis reported 80 and 81 error
calls. The counts use a different checker invocation from the gem.
The extra error was on map. A synthetic example reproduced the change
without Rails or a target checkout. Give an options object these overloads
in an isolated checker test.

```rbs
class Options
  def []: (:name | "name") -> String
        | (untyped key) -> untyped
end
```

Check `Array(opts[key]).map(&:to_i)` with opts of type Options.
With an untyped key the checker selected the String result. With a
Symbol key it selected the fallback, then gave Array an empty tuple
and reported an error on map. The literal :name reproduced the first
case and :other reproduced the second. An unknown key does not justify
a String result. An empty tuple is also insufficient evidence about
the runtime collection.

Check the boundary separately with bin/probe. Define a Ruby reader that
returns "text" for :name and 42 otherwise. Give the reader the symbol
overload and the fallback above. Wrap Options.new[key] in a method with
an unknown argument and add two methods with literal keys. Both Steep
and scarp produced a checked String for :name and left both the unknown
and :other wrappers untyped. There was no observed return-type mismatch.
No false finding has been adjudicated from this experiment.

## Cost of the commands

On the Linux runner, GNU time records elapsed seconds and peak RSS
in KiB around bundle exec sigfactory init and around each frozen stats
invocation. The dashboard converts KiB to MiB. The first measurement
excludes bundle install and database setup. Frozen stats excludes the
regeneration step. The second sample can benefit from warm caches.
Use the same runner class and tool versions for comparisons. A single
run gives no variance estimate. Concurrent RSS is not summed.

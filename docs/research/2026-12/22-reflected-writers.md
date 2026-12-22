# Preserving writer provenance through namespace merging

The existing attribute writer experiment covers both source declarations
and methods observed during boot. The final namespace of a booted class
can contain a method added by a source outline. Checking only the mode
of the project would incorrectly treat that method as observed.

On 042ead99 compare SIGFACTORY_ATTRIBUTE_WRITER set to 0, reflected
and 1. The middle mode requires exactly one matching instance method
in the original boot facts of a class, before merging. The successful
case retains the existing writer checks including alternative lookup
paths. The original mode 1 is unchanged. The experiment does not
require body inference. It is disabled by default.

Ruby's attribute writer returns the argument on normal completion.
Test that property with public_send since Ruby assignment syntax itself
returns the right side even when an explicit setter returns nil. The
generic signature connects one input to the result of that same call.
It cannot justify the type of a future read. A replacement, a conflicting
subclass implementation or an unobserved declaration is insufficient
evidence. This still assumes reliable boot reflection, stable dispatch
and no unobserved implementation. In particular an object can gain a
singleton override after boot. The signature is not a runtime guarantee.

Run bundle exec ruby -Itest test/attribute_writer_test.rb. Inspect the
actual signatures across mode changes in a booted fixture and in a
plain gem. An outline-only setter should remain untyped in reflected
mode even if the class itself was loaded.

## Cached application replay

Read format 77 app facts with Facts.load. Build an RBS environment
loader from facts.libraries.loaded and read the project's declarations.
For each mode generate Signatures.of(facts, declared) without additional
outlines, contracts or body decisions. Parse all changed signatures.
Campfire (input digest prefix f208b8b6) retained seven generic writers
in three changed files. Writebook (6ce86e9a) retained six in five
files. Both output maps matched mode 1 exactly under these conditions.
This is a replay of cached boot data. It measures setter signatures,
not newly typed calls, body decisions or coverage in a fresh Rails boot.
The disabled mode contributes zero to the default output. Compare
a clean generation in each mode with the normal contracts and outlines
before considering a rollout. Check singleton changes, runtime lookup,
reader precision and assignment call diagnostics separately.

Focused Steep and Scarp hint checks passed. The writer suite passed
seven tests and 175 assertions without skips, including Rails boot.

## Frozen call comparison

In scratch copies of the same measured apps retain app, lib, Steepfile
and sig. Compare the saved signatures with just the 13 observed writer
lines changed to the generic form produced above. Run scarp check
--format=json --calls --results --jobs=1 in each copy. Compare call
records by path in both directions. The count below requires kind typed
and a return type without the substring untyped. It is a local proxy.

| App | Ruby calls | Concrete off | Concrete on | Diagnostics off and on |
| --- | ---: | ---: | ---: | ---: |
| Campfire | 5254 | 1240 | 1240 | 143 |
| Writebook | 3322 | 1249 | 1249 | 100 |

No call records changed. Diagnostic records matched after normalizing
generated type variable numbers. The two resolved Campfire writers
still receive unknown arguments. Some Writebook assignment expressions
already had String results from the right side. Generic signatures alone
do not help those consumers. Defer promotion pending evidence of useful
downstream improvements. This comparison does not run inference rounds.

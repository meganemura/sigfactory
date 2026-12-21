# Conditional writes during parameter binding

Base 688acc43. In a private method with parameters
`label:, other: (label = 1)`, a caller providing only a string label
observes an integer when the method returns label. A caller providing
both keywords observes the string. With types_from_bodies both Scarp
and Steep inferred only Integer for this mixed caller set.

Run bundle exec bin/probe test/probes/overload-arguments/default_cases.rb.
The first two cases across both checkers went from two ok and two HOLE
to four untyped. Omission alone would have allowed a precise answer.
Preserve the hold until every path through binding is accounted for.
A literal default without a local write needs no new restriction.

Scan positional and keyword defaults in the method's local scope.
A write there need not execute, so a checker write record cannot
establish the binding for every invocation. Hold the result and
outgoing call arguments and instance variable assignments across the
definition, including copies, later defaults and multiline calls.
Writes to block-local variables are distinct. Dynamic mutation
through reflection remains outside this syntactic check.

Local app/lib Ruby inventory with Reassigned.scan found no new
default-write holds in Campfire (190 files), Writebook (117),
Lobsters (139) or CodeTriage (70). This is a source inventory,
not a target coverage comparison.

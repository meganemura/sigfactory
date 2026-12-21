# Assignment values in the CurrentAttributes experiment

Base 688acc43. Before relying on nullable readers, check how the
experimental writer inventory rules out additional writes. Under H11b
an attributes call can expose a live hash. A local assignment also
returns its right-hand side. Consequently a method ending in
`store = node.attributes` can hand out the store even without a
subsequent read of store. The first added test failed on the base.

Only follow local assignments discarded in statement position. Keep
the existing check on all local uses. Remove iterators from the list
of simple reads. Hash#each and each_pair with blocks return the store,
and a deferred enumerator can keep the receiver. The unit suite
(bundle exec ruby -Itest test/current_attributes_test.rb) passed four
tests and 39 assertions, including the discarded assignment control.

This concerns a possible live store. On ActiveSupport 8.1.4.1 the
standard reader returns a shallow copy. Assigning another user in that
copy did not change the original reader. A separate contract with
stable dispatch could exploit this. Mutable values, reflection and
external writers remain independent assumptions. Keep
SIGFACTORY_CURRENT_ATTRIBUTES off by default.

Calling CurrentAttributes.read_only_lines on app and lib before and
after the change gave identical path and line sets for all 516 Ruby
files. Seven sites qualified in Lobsters, two in Writebook and none
in CodeTriage or Campfire. No additional slots are expected.

## Comparison and frame observations

On 52067536 both additional tests failed. Hash equality can invoke a
different object's comparison with the store itself. The runtime control
clears the store this way. A binding can retrieve the assigned local
without a lexical read. Remove equality and inequality from simple reads
and refuse local propagation in scopes containing explicit frame access,
string evaluation or indirect calls. Hidden frame access and modified
Hash implementations remain outside this screen. All six tests passed
with 58 assertions. The same nine source sites still qualify.

## Aligning a line with one source call

CurrentSite.retained (1db53126) requires complete alternatives. Group
all attributes sends by start line before applying the eligibility
screen. An implicit reader, block or argument-bearing call sharing
that line now prevents the exemption. Reject malformed source too.
The first version required a single-line expression and dropped two
Lobsters sites. ScarpProject.calls_from keys the receiver expression
by start line, so a unique call split across lines can still align.
Keeping that case restores both sites. Seven tests with 69 assertions
passed. The four inventories again match exactly.

This does not establish completeness for generated sends, lexical
rewrites or a Hash with a default proc. Keep the rule experimental.

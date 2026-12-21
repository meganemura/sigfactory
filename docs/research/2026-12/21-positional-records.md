# Passing labelled arguments to a positional parameter

## Motivation

Two private parameters in the saved Writebook 55b7c89f body replay
were refused because the arguments did not match. One method passes
its input to the other. Scarp and Steep report keywords separately.
Ruby 3.4 passes a single hash when the method has one required
positional parameter and declares no keywords.

## Experiment

Set SIGFACTORY_POSITIONAL_RECORDS=1 with body inference enabled.
Only the private parameter decision path reads these sites.
Keep the existing caller, dispatch, unread file and declaration
checks. Require a unique call by path, start line and name, with
a single keyword literal, distinct plain labels and no splats.
Require identical labels from the checker. Exclude initialize,
optional parameters, keyword declarations, rest and forwarding.
Preserve the labels as a record. Restrict field values to known
scalar types or leave them untyped. A record with unknown fields
is partial evidence. Count any gain in outer types separately.

For example, a later splat can replace the value at :code with an
integer even when the written label supplied a string. A computed
key can do the same. An explicit hash argument follows the existing
positional path. Record types describe the input at entry. They do
not prove a mutable hash retains those fields after a write.
Unknown callers or checker values and downstream mutation require
independent review before any promotion.

## Checks

The parameter suite passed 374 assertions in 37 tests on 8f84588e
based on 50a6797a. Compare frozen stats and checks without a baseline
on copies of the same test boot. Keep other experiments disabled.

In a small gem, deliver(label: "book") binds one record to fields.
A second private call passes fields to extract(data), which reads
data[:label]. The generated RBS typed both parameters as records and
all three results as String. Scarp's frozen check passed. Switching
off again removed both record annotations. The CLI test passed 19
assertions and focused Steep accepted the two implementation files.
These are fixture observations only.

## Mutation and transfer

Verify's KeywordFields.principal (2bf96eaa) requires every contributing
packet to contain a requested label. It covers the entry field under
faithful tags and complete calls. It does not establish the result
of reading a hash after a method mutates it. KeywordTransfer (855cbd7c)
supplies two counterexamples to the first experiment. Both clearing
the hash and deleting the key through an alias change the final
read to nil while a frozen check can accept String.

Require a unique instance method definition and one private candidate
with the same required parameter. A direct read can index the argument
by a literal symbol or call non-destructive merge with keyword syntax.
For a bare call forwarding the argument, require its unique private
consumer to pass the same test. Compute the least set from terminal
readers. Reject unresolved cycles, aliases, stores and reflection in
the inspected bodies. This assumes standard Hash dispatch and stable
method resolution. A name-based edge cannot prove receiver identity
or rule out a post-boot hook. Keep this experiment off.

The guarded parameter suite passed 395 assertions in 38 tests.
The Scarp cache toggle fixture still passed 19 assertions. An
additional CLI test checked the three runtime outcomes and parsed
the generated signatures. Only the unmodified control retained
String and both record parameters. Both mutations yielded nil at
runtime and untyped at both parameter sites and the outer result.
The frozen check passed. This regression passed 17 assertions.

## Combining the record and send experiments

The Writebook 55b7c89f replay on 8f84588e with only positional
records and body inference finished four rounds with zero inferred
parameters. Both candidate inputs had an earlier refusal. A computed
send with an unknown receiver can call either method. A separate
saved call sample in the earlier analysis had already filtered out
this edge. The record experiment alone cannot claim either input.

The next local pair keeps SIGFACTORY_SEND_ARITY=1 fixed on 3abea36f.
Interpret it only as an upper-bound experiment. PrimitiveSend.directTooFew
can exclude a direct send with no arguments to a method requiring one
positional argument. An override can supply an extra argument through
super. The prior 4e3195c4 branch refused this for explicit definitions.

The follow-up retains that refusal and screens alias, dynamic method
definition, removal and undefinition syntax across files. The check
is intentionally conservative. A computed definition can name a
dispatcher. This is still not evidence of a primitive implementation
on every possible receiver. Proxies, refinements, generated dispatch,
missing method handlers and code outside the checked files remain
assumptions. Keep both switches off. The parameter suite passed
411 assertions in 39 tests, including a namesake control.

### Receiver changes inside a forwarding chain

A local Ruby control returned nil when a second receiver implemented
`take(item)` by clearing the hash and the lexical private method only
read it. In `other.instance_exec { take(item) }; item[:code]` the
receiver is selected at runtime. Even a unique scanned lexical method
cannot account for a receiver supplied by external code. Refuse blocks,
lambdas and forwarding to a different owner. This removes edges before
the least fixed point described by Verify 5ddb4a8c. Stable dispatch on
the remaining edges is still an assumption. The 117-file Writebook
scan found no dispatcher definition veto on bd0fc1a9. The running
paired generation uses 3abea36f and cannot certify this revision.
Focused parameter tests passed 417 assertions in 40 tests and Steep
reported no errors in parameters.rb. No default change.

### Forwarded record spelling

On the 3abea36f partial Writebook 55b7c89f generation with body
inference and positional records, enabling send arity changed inferred
parameters from 0 to 13 in four rounds. The generator reported 181
method decisions on both sides. That count is distinct from the
return coverage denominator and numerator. The earlier arity-only
artifact differs in two parameter annotations in one RBS file. The
matched arity-only check is pending. Both additional records contain
unknown field types. Do not count them as complete field inference.

One downstream union had five arms, two of which expressed exactly
the same field and type. The generator used label syntax on a direct
call and the checker used a symbol and hash rocket after forwarding.
Results.union compares strings. Match the checker at the construction
site, keeping its stable sorted labels. No change to general union
semantics. Reversing call order yields the same single record and a
nil-valued field remains a separate alternative. This representation
change has no expected slot gain. It relies on the existing restriction
to plain literal symbol labels. No claim of semantic equivalence for
arbitrary RBS strings or of safe open-record reads is intended.

The 3abea36f joint frozen stats reported 171/544 returns, 2442/3322
typed calls and 35 error calls against 171/544, 2416/3322 and 34 for
records alone. Keep disabled pending diagnosis. The spelling change
passed 41 parameter tests with 422 assertions and both CLI suites
with 36 assertions each under Scarp and Steep.

### Matched control completed

Both sides used 3abea36f, SIGFACTORY_SEND_ARITY=1, body inference,
Scarp 0.3.3 and the same partial Writebook 55b7c89f test boot. Only
SIGFACTORY_POSITIONAL_RECORDS changed. After four rounds the emitted
trees differed in one file. Two private parameter annotations gained
record shapes. Each still has an unknown field in at least one arm.
The 74 parameter decisions had 11 versus 13 inferred types. All 601
method and 138 field decisions were identical. These internal counts
are not declaration coverage. Frozen stats had 171/544 source returns
on each side and 2439 versus 2442 typed calls out of 3322, with 35
error calls on each side. The two frozen checks without a baseline
matched by path, line, column, diagnostic ID and severity. Each had
31 errors and six warnings, with no interrupted file. This does not
classify false findings. The extra warning relative to the records-only
run was already present with send arity alone. These runs predate
the later dispatch and spelling guards. Neither flag is ready to ship.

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

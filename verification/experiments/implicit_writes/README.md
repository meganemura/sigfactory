# Writes during argument binding and exception matching

A method with an empty body can still write an instance variable when
called without an optional argument. A rescue can write during evaluation
of an exception class expression and again when it binds the exception.

Entry.lean models two sequences separately. At entry, a supplied argument
skips the initializer, even for nil or false. A failing initializer stops
the sequence before the body. During exception selection, an unsuccessful
match continues, an error stops selection, and a successful match binds
the exception before starting the handler. Both proofs require preservation
of a common state invariant even on abrupt exits. They assume the actions'
contracts and do not certify the syntax translation.

## Reproduction

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/implicit_writes/Entry.lean)
    bundle exec ruby verification/experiments/implicit_writes/replay.rb
    bundle exec ruby verification/experiments/implicit_writes/measure.rb
    bundle exec ruby verification/experiments/implicit_writes/scan.rb

The Ruby replay checks 48 combinations of positional and keyword argument
presence, values and failure points. Eight fail before the body, including
four that leave a string in the slot. The rescue inside the body never
catches those failures. In nine two-test rescue plans, four select the
handler, four raise during matching and one propagates the original error.

## Comparing the verification queries

The fixture seeds each slot with 2 and omits an argument whose initializer
assigns one of five values. It checks the slot after the call and a separate
reader. Three body forms are empty, explicit nil and a parameter read.
The first group uses positional, keyword and block defaults. A larger
group adds lambdas. Only fixed generated fixtures are executed.

The test translator adds optional writes as branches before nonempty bodies.
A second fixture supplies explicit nil for empty bodies and checks that
the observed slots stay the same. The table counts observed kinds missing
from the Lean queries at f3593bf24. Readers already allow nil.

| Cases | Translation | Field misses | Reader misses |
| --- | --- | ---: | ---: |
| 45 | Original | 36 | 27 |
| 45 | Branches | 12 | 9 |
| 45 | Branches and explicit nil | 0 | 0 |
| 60 | Original with hypotheses | 48 | 36 |
| 60 | Branches with hypotheses | 16 | 12 |
| 60 | Branches and explicit nil with hypotheses | 0 | 0 |

Without hypotheses the larger fixture reports 15 havoc sites and declines
all 60 field and reader queries. The conditional runs enable H_lib_ivar_frame,
H_lib_block_self and H_rails_generated without supplying generated method
names. These results do not establish the hypotheses.

In the rescue fixture the original queries miss both the string written by
a class expression and the exception bound to the other slot. Visiting the
tests and target covers the string and leaves the exception type unknown.
This collects possible writes only. It does not reproduce the order of
matching, determine which arguments were supplied or model retries.

The scan translates each of 382 library files separately with those three
hypotheses. It finds 1,180 defaults, including 208 containing calls, and
294 rescue clauses with 411 explicit tests and 57 local targets. The trial
increases reported havoc sites from 775 to 779, adding three global reads
and one each_object call. These are counts of syntax and verification
queries, separate from shipped signature coverage.

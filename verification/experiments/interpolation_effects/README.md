# Effects inside interpolated strings

After assigning 2 to `@x`, evaluating `"#{@x = 'pear'}"` leaves a string
in the slot. Summarizing the whole expression as a string literal loses
the assignment. The experiment translates each explicit part in order
and appends a literal of string type. Only the test subclass changes.

## Measurements

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/interpolation_effects/Parts.lean)
    bundle exec ruby verification/experiments/interpolation_effects/measure.rb
    bundle exec ruby verification/experiments/interpolation_effects/conversion.rb
    bundle exec ruby verification/experiments/interpolation_effects/scan.rb

The measurement generates a Shop with distinct slots for five seeds,
five assigned values and four interpolation forms. Each case runs on a
fresh instance. The table counts cases where the observed final type is
missing from the Lean field or reader query at a4aaf949b. The final
label has its own slot. These are verification queries, separate from
the shipped signature generator.

| Form (25 cases each) | Field misses | Reader misses | Label misses |
| --- | ---: | ---: | ---: |
| Plain string | 20 | 16 | 0 |
| Nested string | 20 | 16 | 0 |
| Two writes | 20 | 16 | 0 |
| Symbol control | 0 | 0 | 0 |

Readers already include nil, accounting for the smaller miss count.
The test translation covers all 300 observations. These are final values
only. In particular the two-write case does not check the transient value.

The scan translates 382 library files separately. With no hypotheses,
reported havoc sites increase from 44,031 to 45,628. With H_lib_ivar_frame,
H_lib_block_self and H_rails_generated enabled and no generated method
names supplied, they increase from 775 to 802 in 19 files. The additions
are 23 method calls flagged as core_meta:method, three core_meta:bind_call
and one SourceFileNode. The scan measures newly visible analysis costs,
not a count of incorrect or improved signatures.

## Conversion boundary

Parts.lean models expression evaluation followed by conversion before the
next part. State includes any observable effects. The model discards text
content and assumes concatenation itself succeeds without further effects.
The append theorem permits grouping parts without changing state or
continuing after an error. The preserve theorem requires both evaluation
and conversion to preserve the invariant, including on failure.

Omitting conversion for arbitrary parts preserves the final state and
termination exactly when conversion always succeeds without changing
observable state. A single part returning an arbitrary value witnesses
necessity. A restricted set of values could allow weaker premises.

The test translation does not model custom conversion. The Ruby control
runs all 64 three-part plans with plain text, an object, evaluation failure
or conversion failure at each position. It observes eight strings, 28
evaluation failures and 28 conversion failures. Omitting conversion
changes the event trace or outcome in 42 plans.

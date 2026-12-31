# Which keyword combinations must a test cover?

Hold the supplied values and required inputs fixed. A mask says which
optional keywords are present. A field's support is a set of presence
bits that determines its resulting tag. Two masks agreeing on these
bits must give that field the same tag.

Coverage.lean proves that it suffices to test every pattern on each
field's support. Different fields may use different witnesses from the
same test suite. The converse holds for a guarantee over all local
predicates. A missing pattern can be distinguished by the predicate
that the pattern has been seen in the suite.

If each tag depends only on its own presence bit, the all-omitted and
all-supplied calls suffice. A required field can ignore its bit. The
fixed_inputs theorem proves this locality for independent alternatives.
The result assumes total observations and fieldwise postconditions.
It does not cover exceptions, joint relationships between fields, or
arbitrary inputs with different values. It does not establish Ruby
dispatch or infer the supports of arbitrary expressions.

## Reproduce

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/keyword_coverage/Coverage.lean)
    bundle exec ruby verification/experiments/keyword_coverage/replay.rb

At 4a79e648b the scan finds 24 keyword-only initializers in lib whose
only statement is bare super and whose defaults fit the replay grammar.
The 255 parameters are reproduced in fresh Data fixtures with generated
names. Required values are symbols and supplied optional values are
integers. The fixtures support nil, booleans, empty arrays and hashes,
Set.new and references to required inputs. No library class is loaded
by the scanner. It makes no assumption about which superclass the
original methods use.

All 41,210 masks agree with the per-field predictions from 48 endpoint
calls. This comparison measures consistency at fixed inputs. A control
with a default reading an earlier optional argument changes the label
type only on one mixed mask. A second control changes a required
binding inside a default. Explicit nil and false skip that effect.

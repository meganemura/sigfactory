# Which value reaches a block read?

An array of records with a field named method does not, on its own,
establish what receives a zero-argument call to method inside a block.
A saved alias can change an element, an iterator can yield a different
object, and the block can reassign its parameter before the call.

## Conditional proof

The Lean relation starts at a snapshot and visits a finite sequence of
values. Each step consumes a head, passes it through dispatch and local
binding, then continues with values drawn from the remaining list.
Reordering, omission and repetition among those remaining values are
allowed. If both transitions preserve a property and all original values
have it, every receiver at a read has it. Two witnesses show that fixing
one transition to identity leaves the other unconstrained.

For this application the property must include the actual implementation
of the reader. The theorem assumes stable safety of each value. It does
not infer a Ruby method owner or rule out later calls on returned values.

## Ruby replay

Five iterators run on arrays of length two through six in seven scenarios.
The test checks the number of visits, membership by object identity,
identity between delivery and use, and writes by an alternate receiver.

| Scenario | Runs | Runs with a write |
| --- | ---: | ---: |
| Ordinary or frozen array | 50 | 0 |
| Replacement with another safe record | 25 | 0 |
| Mutation through an alias or during iteration | 50 | 50 |
| Iterator override | 25 | 25 |
| Rebinding before use | 25 | 25 |

A safe replacement illustrates that snapshot membership is sufficient
under the other premises but can be overly restrictive.

## Scope of a conditional external call

Translate library files individually using the three library hypotheses.
Keep the 32 files whose only havoc reason is core_meta:method. Classify
zero-argument, block-free calls to method by the receiver's lexical
binding. Count syntax even where the translator skips an embedded
expression. The numbered group requires a maximum numbered parameter
of one. The multiple group covers required parameters alongside other
parameters. Other includes calls without an explicit receiver and any
binding outside these categories.

At each stage the current group and all earlier groups are treated as
ordinary external calls. Receiver effects are still translated. These
are hypothetical allowances based on syntax. They do not verify the
conditions in the theorem. A file contributes its checker results only
at the first stage leaving no havoc. Columns below are incremental.

| Group added | Syntax sites | Newly clear files | Results | Typed |
| --- | ---: | ---: | ---: | ---: |
| Other | 62 | 10 | 144 | 4 |
| Single named parameter | 42 | 7 | 87 | 4 |
| Numbered parameter | 25 | 13 | 283 | 5 |
| Multiple parameters | 4 | 2 | 122 | 0 |

The order assigns joint gains to the last required group. The first
stage already assumes all 62 other sites. The count of non-null type
sets is not a count of correct or shipped signatures.

Run from the repository root

    (cd verification/lean && lean -E hasSorry ../experiments/block_receivers/Receivers.lean)
    bundle exec ruby verification/experiments/block_receivers/replay.rb
    bundle exec ruby verification/experiments/block_receivers/measure.rb

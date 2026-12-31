# Projecting Data slots into a hash

For an ordinary Data instance the no-block builtin to_h uses the stored
slots. A public reader can return something else. The initializer can
also change the value before it reaches its slot.

Projection.lean uses a list of named slots with first-match lookup.
The transport theorem transfers a partial set of tag facts to a returned
row if the projection preserves lookup at those keys. The reader_iff
theorem characterizes when rebuilding the row through readers preserves
all tags. Each reader has to agree with the corresponding stored tag.
The model assumes stable readings, and does not establish dispatch,
the input facts, or preservation of nested contents after the read.

## Reproduce

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/data_projection/Projection.lean)
    bundle exec ruby verification/experiments/data_projection/replay.rb
    bundle exec ruby verification/experiments/data_projection/scan.rb

Six values exercise each of eight Ruby constructions. A miss means the
predicted key and class mapping differs from the observed result.

| Construction | Input misses | Reader misses | Builtin projection checked |
| --- | ---: | ---: | ---: |
| Plain | 0 | 0 | 6 |
| Subclass | 0 | 0 | 6 |
| Reader override | 0 | 5 | 6 |
| Initializer conversion | 5 | 0 | 6 |
| Custom to_h | 5 | 5 | 0 |
| Prepended method | 6 | 6 | 0 |
| Conversion block | 5 | 5 | 0 |
| Member named to_h | 6 | 6 | 0 |

The replay uses method ownership only in a controlled fixture with
unchanged Data and no refinements. It observes the builtin directly as
a reference and checks symbol-to-proc calls separately. The separate
array control demonstrates sharing across two fresh returned hashes.

## Inventory

On 07a9864e1 the Prism scan reads 383 library files. It recognizes
simple constant assignments to Data.define with explicit symbol
arguments outside method bodies. It skips 13 empty or dynamic argument
lists. The 403 unique textual owner paths have 2,026 fields. Of these
owners 25 define an initializer and seven define to_h. None declares
a to_h field or an explicit reader override. The remaining 371 are
screening candidates only. The inventory combines lexical names across
files without resolving constants, singleton classes, aliases, generated
methods, inheritance or module insertion. It makes no claim that these
classes are used at a conversion site or gain signatures.

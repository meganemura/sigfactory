# Ordered operands and stable keys

The experiment reads a narrow source grammar before translation loses
operand identity. It retains array positions and visits hash entries in
source order. For the tested primitive keys Ruby overwrites an earlier
value for an equal key and leaves the first insertion position intact.

Ordered.lean proves array tag order given correct operand tags. It also
proves that folding tagged entries agrees at each key with tagging the
result of folding values. The two folds share key identities. The proof
models lookup, not hash enumeration order, custom equality, argument
evaluation effects or mutation after return. A separate witness shows
why collisions matter even among keys of one class.

## Synthetic replay

A tag supplied for an argument must describe its value when used. A
supplied call result must cover every occurrence. No inference of these
facts is attempted. The first replay compares five pairs of method
bodies with twelve input pairs of distinct classes each. The second
uses four bodies over all ordered pairs from seven values, including
equal and unequal keys of the same class.

| Inputs | Calls | Tags only matched | Tags only unknown | With exact keys matched |
| --- | ---: | ---: | ---: | ---: |
| Paired bodies | 120 | 96 | 24 | 120 |
| Nested values and collisions | 196 | 98 | 98 | 196 |

The exact-key column uses actual input keys supplied before evaluation,
including nil. Such facts can vary across calls. A class tag alone does
not determine them. Each tags-only prediction is spelled as a tuple
or record and parsed back with RBS. This checks syntax and structure
for the fixture vocabulary. It does not justify exporting a single
signature across inputs or prove future writes safe.

Five controls with unsupported operations stay unknown without extra
facts. Other examples demonstrate a write through an alias and a
repeated call whose second result changes class. A tag observed on
the first call alone yields a wrong prediction for that receiver.

## Syntactic inventory

At 07a9864e1 the scan of 383 library files selects methods with one
statement consisting of a direct array or hash literal. Each column
after the total counts a disjoint group in order of increasing evidence.

| Body | Total | Closed | Parameter tags | Call tags also allowed | Outside |
| --- | ---: | ---: | ---: | ---: | ---: |
| Array | 37 | 1 | 3 | 6 | 27 |
| Hash | 11 | 1 | 1 | 1 | 8 |

The scan uses placeholders for required positional parameters and then
for direct calls without arguments or blocks on those parameters or
implicit self. A placeholder only identifies a dependency. The counts
do not establish usable RBS types or gains in the product.

Run from the repository root

    (cd verification/lean && lean -E hasSorry ../experiments/ordered_shapes/Ordered.lean)
    bundle exec ruby verification/experiments/ordered_shapes/replay.rb
    bundle exec ruby verification/experiments/ordered_shapes/scan.rb

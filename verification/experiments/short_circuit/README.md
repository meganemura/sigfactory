# Which short-circuit expressions can return nil?

Run `bundle exec ruby verification/experiments/short_circuit/measure.rb` from the
repository root with the pinned Lean toolchain installed.

The test builds 40 Shop methods of the form `first op (x op last)`.
Each operator is independently `&&` or `||`. The first operand reads `b` or
`x`. The last reads either parameter or is true, false or nil. All six inputs
for `(bool, bool?)` are run for each method. A method is nullable if any input
returns nil. Each Ruby result supplies a separate Lean check for nil.

The current translator emits a sequence for both operators. Grouping by
equality of the whole translated program gives the following counts. The
last three columns count **methods**. Mixed groups contain both results.

| Information retained | Groups | Always Boolean | Nullable | Mixed |
| --- | ---: | ---: | ---: | ---: |
| Translated program | 3 | 0 | 8 | 32 |
| Also both operators | 12 | 4 | 24 | 12 |
| Also which parameters the first and last operands read | 32 | 9 | 31 | 0 |

For example, `b && (x || true)` always returns a Boolean, while
`b && (x || x)` returns nil for true and nil. Dropping any one of the four
added fields leaves a mixed group in this sample.

The Lean theorem covers arbitrary finite chains with an atomic left operand
at each step. Local reads use a fixed environment of nullable Booleans.
A terminal Boolean literal can lose its truth value when checking for nil.
An operand controlling a branch needs its truth value. The result holds for
each supplied environment. Coverage of all possible inputs is a separate
obligation, discharged here by enumeration for the two parameters.

The experiment builds the Lean expression from the grammar alongside the
Ruby source. It does not verify parsing or translation, model effects or
emit signatures. The counts measure distinguishability within this sample.

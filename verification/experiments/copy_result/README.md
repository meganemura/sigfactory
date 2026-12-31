# Which copy carries an override?

Run `bundle exec ruby verification/experiments/copy_result/check.rb`.
The script takes no input. It executes its own generated examples in Ruby.
It does not run the type checker or change any signatures.

Each example starts with a mutable String containing `YQ==`. A singleton
definition of `unpack1` returns either 42 or a string literal. For
`t.unpack1("m")`, the experiment predicts the result class from that body
and the expression that produced `t`. It also predicts whether `t` is frozen.

| Operation on the fixture | Result class of the next unpack1 | Frozen afterwards |
| --- | --- | --- |
| Local read, parentheses, one-element array fetch at zero | Preserve | Preserve |
| freeze | Preserve | Yes |
| clone without arguments | Preserve | Preserve |
| dup | String | No |
| Unary plus | String if frozen, otherwise preserve | No |
| Fresh frozen literal | String | Yes |

The default method decodes this particular argument and content to a
string. A copy that lost the singleton method follows that default.
For example, `s.clone` keeps the integer override while `+s.freeze`
drops it. Object identity alone cannot distinguish those two results.

Seven initial expressions and one layer of compositions give 41 distinct
source spellings. Ruby 3.4.10 and 4.1.0 agreed with all 82 result and
frozen-state predictions and all 164 subsequent calls to `upcase` and
`even?` (including expected missing methods). Eight negative controls
check that unsupported inputs receive no prediction.

The interpreter assumes the fixed setup in the script, ordinary core
operations, no other writes and frozen string literals. It only reads
one expression after setup. It would need more evidence for subclasses,
copy hooks, mixins, control flow, arguments with effects or later changes
through aliases. These counts describe generated examples only. They
do not establish a general Ruby rule or an improvement in diagnostics.

# The element types of a list or a hash that a constant holds

`lists_cases.rb` are cases for `bin/probe`. Each declares the constant with its element types, as a rule that reads the literal would write it, and changes the list with no plain name of the constant beside the change. The type of `NAMES.last` must be untyped, or hold the value.

Conditions a rule needs, each with cases that give a wrong type where it is missing:

- The constant is reached by a text that spells more than its last name (`const_get("Q::NAMES")`), or by a computed one (`const_get(name)`, `constants.each`).
- A method that ends with the constant is run with no text that names it: `to_ary`, `to_a`, and `to_hash` by `Array()`, `Hash()`, and `Array.try_convert`; `method_missing` and `const_missing` by any name; `names` and `[]` by `(q.names ||= []) << 1` and `(q[0] ||= []) << 1`, whose nodes are no plain calls.
- The app gives a reading method another body, by `class Array; def first(*) = push(1); end` or a module that `Array` prepends.

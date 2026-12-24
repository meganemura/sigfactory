# A library's line that needs a block of the frame

A line such as `block.binding` in a loaded library writes a local only through a block or a lambda of the def, so a def that holds neither keeps its types. Asked of the head `6ab4edd36`.

- `frames.rb` runs 33 ways a def may hand a library a Proc and compares what Ruby's local held after with what the reader says. 5 of them change the local of a def that keeps its types, all of one kind: a literal string of code that holds a block or a lambda, run by `eval`, `instance_eval`, `class_eval`, or `Kernel.eval`.
- `shop_cases.rb` shows the wrong type in a booted shop: `::Integer` where the value is nil. `main` at `fe2bf92ff` leaves the def untyped.

A way out: a call of `eval` or its kin with an argument counts as a block of the def.

Quiet for good reason, as Ruby showed: `&:name`, `&method(:name)`, a method object's proc, a composed or a curried one, and a block that came from outside give no Binding of the def.

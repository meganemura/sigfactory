# Rules that type a parameter

Forms against the rules on parameters: a `new` on a library's class, the
parameters of a test class, what a method hands its block, a body that
rescues, and a parameter used as the key of a constant Hash.

- `new_cases.rb`, `block_cases.rb`: cases for `bin/probe`. The controls have a type, every other row must have none or a true one.
- `pure.rb`: asks `Needs` and `PlainHashes` alone, beside what Ruby does. Seconds.
- `shops.rb`: one booted shop a form for `new` and the test classes.
- `right.rb`: right uses in a copy of the shop. Each runs, so `check` must say nothing of one.

Conditions found:

- A name that a text gives a class is read from the parse of the text, not by a pattern: `for Pack in [Own]`, `FIRST, (OTHER, Pack) = 1, [1, Own]`, `Pack \` with the `=` on the next line, and `Object.class_eval("\x50ack = Own")` all give one.
- A body that tells a class apart through another method (`raise unless ok(x).is_a?(String)`) takes more than any value.
- A Hash with a `default` method of the app's own, or a `default_proc=` sent by a name built from parts, hands the key to that code.

Trap: the shop's `TypedId` defines `self.[]`, `hash` and `eql?`, and `title` is replaced there, so a form with one of these names tests nothing in the shop.

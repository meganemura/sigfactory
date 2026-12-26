# Exits after a safe call

`x&.to_s and return 0` goes on where `x` is nil, and the checkers take the nil from `x` after it.
`MisreadForms` leaves such a def untyped where it finds the exit and a later read of the same receiver.
`cases.rb` asks which spellings it does not find, beside `next` with several values and picks from a list of expansions:

```sh
bundle exec bin/probe --checker scarp verification/safe_call_exits/cases.rb
```

At d79096a09, 11 cases are a HOLE with scarp and with Steep: `::Integer` where Ruby gives nil. The commit before it had 29.

- The exit stands in both arms of an `if`, a ternary, or a `case` (3).
- The value is read again under another spelling: `self.top` or `top()` and then `top`, `@top` and then its `attr_reader`, or the other way (4).
- The value is read again through another local: `y = x` before the exit, or `(y = x)&.to_s` (3).
- The value is read again as `{ x: }` (1).

Every case of `next` and of a pick is right or untyped there.

# What an attribute writer of a record is given

A record's own `attr_accessor` has a type when every write of it is one that the checker says.

- `more_shop_cases.rb`: 20 ways by which a hash, or a value of another class, reaches a writer, and three right ones. One form that is seen takes the types of every writer in the shop, so each runs alone beside a right one: `ONLY=zwaa,zwad`.
- `operator_writes_cases.rb`: a writer called by an operator, alone and beside another write on the same line: 33 forms in one shop, each with a class and an attribute of its own.

Run them with `bundle exec bin/probe --checker scarp <file>` from a checkout of the head under test, with the shop's bundle installed.

At 72664fcac and at 67e7f23eb:

- `more_shop_cases.rb`: 1 wrong, `r.note += text; r.note &&= 1` beside `r.note = ""` on its line.
- `operator_writes_cases.rb`: 8 wrong, each with two writes on one line, the first a plain one: the checker gives a row for the first alone, and the line then looks said.

`definer_objects_cases.rb`: a writer of a plain class made by a method object of `attr_writer`, a symbol proc, `bind_call`, and the like, in 32 ways. At fbd13962c none is wrong, and the control keeps its type.

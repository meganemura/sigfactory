# A local that is written again where the checker does not follow

`x = 1; [1].each { x = "a" }; x` holds a String, and both checkers read an Integer. A def that reads such a local stays untyped, or its text tells the checker that the local is untyped (`@type var x: untyped`) or holds the union of what is written. Ruby runs each case here, and RBS's own run-time check says whether the written type holds the value.

- `mixed.rb` puts defs together by chance out of a first value, a test around the rest, a write, a read, and a layout. `SEED` and `COUNT` choose them, so two checkouts get the same defs.
- `spread.rb` gives about 70 values to about 43 forms of `a, b = value`.
- `exits.rb` asks what a result that does not read the local may still take from it.
- `numbers.rb` compares such locals with `<` and `<=`, which narrow a class.
- `kept.rb` keeps the local in a variable or a list that another method reads.
- `on_main.rb` holds the forms beside the rule: the parameters of a block that take a value apart, the value of a multiple assignment, and `Set#merge`.

## What the cases showed

A note on the local holds for every write, since both checkers give a declared local its declared type at each write. What a test leaves is the exception, and a def with a test of the class or of nil gets no note.

> A union stands only where each write has a type that the checker gave whole, a write that always runs comes before all else the def does with the name, and no condition reads the local.

> What the text says of a local decides what the checker prints for its writes. A rule that compares the writes of a local (all of one type, so the checker was right) must not ask about a local that has a note, or the rounds of writing and checking turn between two answers and never settle.

Two forms are beside the note, and a rule on the local alone does not reach them:

> A copy carries what the local held: `y = x; @kept = y` keeps the wrong type on a line that does not name `x`. The lines of a held local are its own and those of each local that took from it.

> A block or a lambda that reads the local may run after a later write: `go = -> { x }; x = "a"; go.call`. A read inside one counts as one that the checker does not follow where a write of the local comes after the block in the text, or where the block runs again.

## A local that `||=` and `&&=` keep

`or_writes.rb` is a set of tables for `mixed.rb` (`TABLES=or_writes.rb PART=15`): `x ||= V` and `x &&= V` in 43 places each, on 36 first values. `kept_lists.rb` holds 130 plain forms of a list or a hash that the write keeps.

Read at 8e0e6f411 and again at a70a14139, about 4,000 defs each, with Steep and scarp. No wrong type that main does not have. At 8e0e6f411 one form took every type of the project with Steep, because the rounds never settled: `x &&= (Src.maybe(flag) || x)`. At a70a14139 it settles.

Three defs are wrong there and on main 115f99a47, by one shape: a local tested before a loop, written in the loop, copied, and the copy stored.

```ruby
if x.is_a?(Integer)
  i = 0
  x = :t while (i += 1) < 3
  y = x
  @v = y # Integer | nil, and Ruby gives :t
end
```

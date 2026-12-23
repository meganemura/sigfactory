# What keeps the places of a tuple

The checker gives each place of a tuple, as `7.5.divmod(2)` gives one, a type of its own, and keeps it there after the elements moved. The rule in `CollectionFlow` lets the places stand under a list of reads (`PLACE_READS`). These cases ask two things of it: does code that moves the elements get past the list (`cases.rb`, 120), and does a listed read give what the checker says (`read_cases.rb`, 112)?

```bash
bundle exec bin/probe --checker scarp verification/places/cases.rb
bundle exec ruby verification/places/self_returns.rb
```

`cases.rb` takes two and a half minutes on three processes.

## At f17c678e5

Eleven are wrong, on Steep and scarp, by five causes. All are wrong on main 89a7d7637 too, with inference on.

| cause | cases |
|---|---|
| Another name by a pattern | `a => [_, _] => b; b.shift`, `case a in [_, _] => b` |
| The receiver given back as an Array | `a.to_a.shift` |
| A `===` that no call shows | `case a when ->(b) { b.shift }`, `in ^(->(b) { b.shift })` |
| The value of a block | `[1].map { a }`, `Array.new(1) { a }`, `hold { a }.shift` with `def hold = yield` |
| A signature of RBS | `a.reject { … }.first` |

None of the 24 names of reads that a method of the app has too (`def select(list) = list.shift`) gets past it, and none of the ways to call a lambda.

One condition closes the first four, and it is shorter than the list of names a value may get: the places stand only where each read of the local is the receiver of a listed read, the right side of a multiple write, a test, or the def's own value. In any other place, a pattern, the subject of a `case`, a literal, the end of a block, `next`, `break`, the value is gone.

## Three signatures that say self

`self_returns.rb` calls every method that RBS's core signatures give `self` or `instance` on an object of a subclass. 256 of 259 give one. The other three give another object:

- `Array#reject` is an alias of `delete_if` there, so `7.5.divmod(2).reject { … }` keeps the tuple, and `Rows.new([1, 2]).reject { … }` with `class Rows < Array` is written `::Rows`, where Ruby gives an Array.
- `Enumerable#each_with_index` with a block, on an Enumerator: `[1].each.each_with_index { … }` gives the Array.
- `String#unicode_normalize` of a subclass gives a String. No written type stood on it: the case is untyped.

`self_cases.rb` has them in code. `[]`, `at`, `dig`, `fetch`, `first`, and `last` with an index in any spelling, multiple writes, block parameters, and patterns gave what the checker says in all of `read_cases.rb` but `reject`.

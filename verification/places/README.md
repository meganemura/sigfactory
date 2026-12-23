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

## At e194623fe, on main since 7cac24d27

`Places` says where the value of a variable may stand. `kept_cases.rb` has 195 ways past it. 29 are wrong, on Steep and scarp, by three causes.

1. **A write that gives its receiver back (17).** `hold { xs << "c" }.push(1)`, `case xs.sort!`, `(xs << "c").public_send(:push, 1)`. `leaves?` follows the calls of `PLACE_BACK`, which are reads. `<<`, `sort!`, `concat`, `delete_if`, `keep_if`, `fill`, `unshift`, `append`, `prepend`, `insert`, `shuffle!`, `reverse!`, `sort_by!`, `clear`, and `replace` give the list back too. Condition: `leaves?` follows each call that may give back its receiver (`SELF_RETURNING`), and a call on such a value counts as one on the variable.
2. **Another list with the same tuples (8).** `ys = xs + []`, `xs[0..]`, `xs | []`, `xs.slice(0, 1)`, `xs.flatten(0)`, `xs.group_by { 1 }[1]`, `xs.each_slice(1).first`, `xs.slice_when { … }.first`, then `ys.last.shift`. `dup`, `map`, `select`, `reverse`, and 28 more are followed. Condition: where the checker types a write as a tuple or as a collection that holds one, its name is another name of every variable in the value written, whatever the calls between are.
3. **A tuple in a tuple (4).** `a.first(1).each(&:shift)`, and `a.include?(cut)`, `a.index(cut)`, `a.count(cut)` where `cut` is an object of the app: they compare each element, so `cut.==` is handed the inner tuple. Condition: `include?`, `member?`, `index`, `find_index`, `rindex`, `count`, `key`, `value?`, `has_value?`, and `delete` ask an argument as `==` does, for a value that holds a tuple; and `&:name` with a name that is no listed read is a call of that name on each element.

Another name given before the write (`tap`, a chain of writes, a list of a constant), an enumerator that gives the receiver back, an instance variable that a method hands out, a bare `super`, and a frame's `binding` are held in all of the cases.

## A block with one parameter

`yielded_values.rb` asks Ruby what a block with one parameter gets from an Enumerator that yields two values. `%w[a b].each_with_index.map { |word| … }` gets `"a"`; RBS says `[String, Integer]`. It is so under `all?`, `any?`, `collect`, `collect_concat`, `count`, `each`, `filter_map`, `find_index`, `flat_map`, `map`, `none?`, `one?`, `take_while`, `to_h`, and `uniq`, after `each_with_index`, `with_index`, and `each_with_object`. Under `select`, `find`, `sort_by`, `group_by`, and the others the pair is packed, as RBS says. `_1` and `it` are the same. `&:upcase` calls `"a".upcase(0)`, which raises.

- With inference on, `%w[a].each_with_index.map { |a| a }.first` is written `[String, Integer]?`.
- With inference off, `words.each_with_index.map { |word| word.upcase }` is refused, and it is right.

Condition: in such a block the parameter has the type of the first place of the tuple.

# A def that ends with a call and its block

The last statement of a def is often a call with a block, such as `rows.map { |row| row.id }`.
The checker solves that call from the type the signature gives the def's result, and while inference runs that type is `untyped`, so the block is not read.
A rule may read the statement as `v = CALL; v` instead, as the checker does for a call that is written to a local.

## What the type stands on

Ruby gives the same object either way, since a read of a local gives what was written to it.
So the type of the def is right exactly where the checker's type of the call is right, and the rule adds no way of its own to be wrong as long as:

1. The name `v` is free: no read, no write, and no `binding` or `eval` in the def can tell that it is there. A name that is taken changes what a read gives.
2. The rewritten text parses to the same calls, on the same lines and columns.
3. The block has no other exit (`next`, `break`), since the checker reads neither.

## What was run

`ends.rb` calls every method of Ruby's own classes that RBS declares with a block, on 24 receivers, with every list of arguments that Ruby takes, as the last statement of a def.
Ruby runs each def, and RBS's run-time check says whether the value has the type that sigfactory wrote.
With eight kinds of block that is 10,321 defs (scarp):

| | right | `untyped` | wrong |
|---|---|---|---|
| without the rule | 6,198 | 3,977 | 146 |
| with the rule | 6,574 | 3,602 | 145 |

- No def is wrong with the rule that is right without it.
- 390 results gain a type, 964 get another right type (most of them `Array[untyped]` to the type of the element), and 14 lose one: `filter_map { false }`, where the checker finds no element.
- The 145 are wrong with a local in place of the rule too, and with both checkers. The signatures of Ruby's own methods are wrong there:

| call | the signature gives | Ruby gives |
|---|---|---|
| `map`, `collect`, `flat_map`, `collect_concat`, `select`, `filter`, `find_all`, `reject`, `grep`, `grep_v`, `take_while`, `drop_while`, `filter_map`, `uniq` on an `Enumerator::Lazy` | `Array` | another `Enumerator::Lazy` |
| `each_with_index` with a block on an `Enumerator` or an `Enumerator::Lazy` | an enumerator | what the enumerator's own `each` gives |
| `to_enum`, `enum_for` on an `Enumerator` or an `Enumerator::Lazy` | an enumerator whose `each` gives the receiver | one whose `each` gives what the receiver's `each` gives |
| `inject`, `reduce` with a block on an empty `Hash` or `Range` | the type of the element | nil |

`names.rb` has seven defs where a `v` is spelled `v:` with no value, `v::X`, `{a:v}`, or `x ?a:v`. The search for the name does not see these, so the rule takes the name `v` though it is there.
No type is wrong for it with either checker: at most a type of an element is lost.

## Running it

```sh
SIGFACTORY=<checkout> bundle exec ruby -W0 verification/block_ends/ends.rb FOLDER
```

FOLDER must be new; its `rows.tsv` holds a line per def (verdict, code, type), so two checkouts can be compared.

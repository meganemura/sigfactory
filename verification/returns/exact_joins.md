# Joins that keep untyped

What a method gives when one arm of an expression inside it has no type.

```ruby
def first_label(cart, fallback)
  [cart].map { |c| c.empty? ? fallback : "full" }.first
end
```

`fallback` is untyped, so the block gives anything, and so does the method.
Steep types the block's value as `String`: its join of the arms of an `if` leaves an untyped arm out.
The array is an `Array[String]`, its `first` a `String`, and sigfactory wrote that type.

A checker that reports to a reader may do this. An untyped arm names no mistake, and the other arm still can.
A type that is written down leaves out every value the untyped arm can have, and each type built on it leaves them out too.

## Where the checker leaves untyped out

- The arms of an `if`, a ternary, an `unless`, and a `case`, joined by `TypeConstruction#union_type_unify`.
- The keys and the values of a hash literal (`type_hash`), so `{ a: 1, b: fallback }` is a `Hash[Symbol, Integer]`, and `**fallback` adds nothing.
- An arm of a `rescue`: Steep leaves out an arm that is below `bot`, as one that raises is, and `untyped` is below every type.
- Two arms that differ only in an untyped part. `Array[untyped]` and `Array[String]` hold each other, so the checker keeps either one, by their order.

sigfactory has refused such a value where it stands at an exit of the method.
It could not see one inside a block, an array, or an argument, since the value's type no longer shows that an arm was left out.

## The rule

While sigfactory reads bodies, and only then, the checker joins types so that nothing untyped is left out:

1. Where one arm is untyped, the join is untyped.
2. Where two arms hold each other and one has an untyped part, that one is the join. Where each holds something untyped that the other does not, the join is untyped.
3. A key or a value of a hash literal is untyped where one of them is. A `**` of anything but a Hash with both typed makes both untyped.
4. An arm whose type is `untyped` is not taken for one that raises.

The checker carries the type from there, to the element, the receiver, the argument, and the next call.
So there is one place to ask, and no list of the ways a value can go on.

`sigfactory check` joins types as Steep does, so what it reports does not change by the rule itself, only by the types that are written.

Steep gets the rule from `SteepJoins` in `lib/sigfactory/project.rb`.
scarp has it as `--exact-joins`. With a scarp that does not know the flag, Steep reads the bodies.

## What it does not reach

A method that changes an array or a hash in place can put an untyped value in one that the checker typed before, as `[1].map! { fallback }.first`. No arm is joined there.

## Cases

`test/probes/exact-joins/` has 101 cases: a join in a block and what the block's caller gives, the value as it goes on, the other places a join can stand in, and arms that differ in a part.
Steep and scarp gave a wrong type in 31 of them before, and give none with the rule.

## What it gives

Results with a type, with types from bodies and templates on, and the lines that `sigfactory check` prints:

| | Before | After | Lines before | Lines after |
| --- | ---: | ---: | ---: | ---: |
| Writebook | 167 | 168 | 41 | 41 |
| CodeTriage | 102 | 102 | 75 | 75 |
| Campfire | 3 | 3 | 105 | 105 |
| Lobsters | 385 | 384 | 156 | 156 |

Lobsters loses `Story#parsed_links`, whose `Array[untyped]` came from a join that left an arm out.

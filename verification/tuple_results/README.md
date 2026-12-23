# A method that ends in a list of fixed length

`def pair = [1, "a"]` is typed `Array[Integer | String]`, and `count, word = pair; word.upcase` is refused though it runs.
The question here is when `[Integer, String]` is right in its place, asked before the rule lands and without repeating it.

- `callers.rb`: 170 callers read with both types from a signature written by hand, on Steep and scarp, each run in Ruby.
- `built.rb`: the callers that run, through sigfactory itself with the rule off and on.
- `changed_cases.rb`: 396 ways to change, share, or take apart such a list, for `bin/probe`.

Steep and scarp answer the same in all of `callers.rb`.

## What a tuple brings and costs

With the types written by hand, 39 callers that run lose their refusal and 4 lose a part of it.
Six gain one, and 16 that raise are no longer refused, since a change of the list leaves a tuple's places as they were.
So a tuple is no better type of the same value: it is right only while nobody changes the list.

## Conditions

A list that is new at each call has one name when the caller gets it.
Its places stand while that stays so, and while each use is a read that the checker follows.
The rule keeps that as an allowlist.
At a trial copy, 144 of the 396 cases have a type that holds the value, 240 have none, and 12 have a wrong one, by the four causes below.
Most of the 240 lose their type to another rule, on lists that a method changes or hands on, so they say nothing of this one: when that rule grows, run them again.


1. **A read of the local whose value goes on without its type.**
   `(got.size > 1 ? got : other).reverse!`, `(found || got).reverse!`, `[1].each { break got }.reverse!`, `while true do break got end`.
   The checker joins the two branches as an Array, or types a `break` as what the call gives without it, so no type names the tuple there.
   The condition: a read of a local that holds the tuple is itself the receiver of a listed call (parentheses aside), what names are taken from, a test, or what the method gives back.
   Any other read is another name, also as the receiver of a call or the value of a `break`.
2. **Code that runs after a `return`.**
   `return list` with `ensure list.reverse!`: the checker reads the `ensure` with `list` untyped.
   The condition: a call on a local that holds the tuple counts by the local's name, with any receiver type.
3. **Ruby hands the list to code of the app.**
   `got == other`, where the class of `other` has `to_ary` and its own `==`, runs that `==` with the list.
   The condition: the argument of `==`, `!=`, and `eql?` is of Ruby's own classes, or no class of the app has `to_ary`.
4. **A name that a block gives a default.**
   `[pair].map { |one, two, more = :b| more }`: a place past the end is `nil` for the checker, and the default is not read.
   This one stands without tuples too: see below.

## Refusals that only the tuple brings

`built.rb` puts the 154 callers through the trial copy itself: 111 are quiet, 39 have a line with and without the rule, and 4 have a new one.

- **Two exits that take turns with nil.** This is a common way to give a result or an error:

  ```ruby
  def found(id) = (row = rows[id]) ? [row, nil] : [nil, "none"]

  row, error = found(3)
  return error.upcase unless row
  row.total
  ```

  Without the rule the type is `Array[Row | nil] | Array[nil | String]`, and the checker says nothing of the names taken from it.
  With `[Row | nil, String | nil]` it refuses `error.upcase`, or `row.total` after `if error`: no type says that one is nil where the other is not.
  `[Row, nil] | [nil, String]` is refused in the same way.
  The condition: where the exits differ on nil at a place, the method keeps its Array type.
- **A list inside the list.** `(count, word), kind = nested` with `[[1, "a"], :b]`: the inner list keeps its Array type, `[Array[Integer | String], Symbol]`, so `count.odd?` is refused now.
  The condition: the inner literal becomes a tuple too, or the outer one stays an Array.
- **A list that a call spreads.** `takes(*pair)` and `format("%d %s", *pair)`: "Cannot pass a value of type `[Integer, String]` as an argument of type `Array[[untyped, untyped]]`".
  The condition: a list that a call spreads keeps its Array type.
- `first(1)`, `last(2)`, and `list << [2, "b", 3]` beside a pair would be refused as well. The rule takes the Array type there, as it should.

## On main, with no tuple

A block's parameter with a default, past the places of the element, is typed `nil`:

```ruby
[[1]].map { |one, two = :b| two.to_proc }        # Type `nil` does not have method `to_proc`
{ a: 1 }.each { |key, value, more = "x"| more.upcase }
```

Both run, so the refusal is false with inference off, and with inference on the method's result is written `nil` where it is `:b`.
The type of such a parameter is the element's joined with the default's.

## The second version, at dd4a70586

`escape_cases.rb`: 51 texts in which the list gets a second name by a way that no write of a local and no call row shows, and is changed by it. One cause is left, on both checkers: `case got; when turn` asks `turn === got`, and a method object, a symbol's `to_proc`, or a proc in a local, a parameter, or an instance variable then holds the list. A test by `case` is a read only where each `when` is a literal, a constant that names a class or a module, or a range or list of them. A constant that holds a lambda, a lambda written there, and a class with a `===` of its own are held already.
The other ways are held: multiple writes, `for`, patterns, defaults, parameters of blocks, a lambda that outlives the method, a receiver with no type, `each` that gives the list back, constants, class variables, `binding`, `eval`.

# One write in a def that holds a changing collection

Today every line of a def that names a changing literal collection is held: a value written there may be the collection or come from it, and the checker types the collection from its literal.
So `@item = item` beside `@seen = []` has no type once any def runs `@seen << x`.

The candidate keeps the type of one write `@x = V` in such a def where V is a literal of a scalar, or a read of a parameter of the def that the def names nowhere else, with `@x` named nowhere else, neither in the closure of the literal collections, no call in the def that reaches its frame by name, and no default that names another value.
Its claim is that such a write says no more than it would in a def of its own. This entry looks for what a def of its own does not have.

## What the joined def adds

A def that holds the write alone has no other statement, no block, and no second name on the line. Each condition below is one of those.

| | What can go wrong | Condition |
| --- | --- | --- |
| The read | A block's or a lambda's parameter, or a block-local, has the parameter's name. Prism gives the read depth 0 in both scopes, so the name and the depth do not tell them apart. | The read is the parameter's only where the scopes between the read and the def are as many as its depth. Refusing any second node of that name in the def, of any class, is simpler and loses little. |
| Writes of the parameter | `item \|\|= v`, `item &&= v`, `item += v`, `item, other = v, 1`, `v => item`, `for item in list`, `rescue => item`, a named capture. None is a plain write node. | "Named nowhere else" counts every node that carries the name: the four write classes and the target, beside the read. |
| The default | `item = pick` runs code of the def that makes the value, and the flow draws no edge from a default to the parameter. | No default, or a literal of the scalar kinds. |
| The frame | `module_eval` of a string and `Kernel.binding` rebind the parameter as `eval` and `binding` do. | The predicate the flow already has for a def's frame, not a second list: it holds `module_eval` and a send of a frame's name. |
| The line | `@last = item; @first = seen.last`, or `@last = item; keep(seen.last)`: the other write and the argument are still values from the collection. | The hold is lifted for the write, by its line and its variable, never for the line. |
| The write | `@x \|\|= item` and `@x, @y = item, 1` read or share. | The plain write alone. |

Today's flow keys a local by its def and its name, with no scope. That errs on the safe side for a block's parameter on a collection, which gets an edge under the parameter's name, and it draws none for a lambda handed on with `&`.

The first of the two kinds of value, a literal, needs none of these: its type does not depend on the def around it.

## The cases

`verification/collection_lines/cases.rb` has 15 cases in the form of `bin/probe`. The def holds a local the checker types from its literal as an array of integers, which then takes a value of no known type, so a value read from it is typed as an integer and is a string at run time.
Two are controls, where the write is the parameter's. In the other 13 the write stores that string, by one of the ways above.
On main (1d7b322c) all 15 read `untyped`. With the rule, the controls should hold 2 and none of the 13 should read HOLE.

## Beside the rule: a frame written from the method that takes the block

One way to write a local has no node in the def at all: the def hands a block on, and the method that takes it writes through the block's binding.
`run` holds `x = 1`, hands a block to `Other.swap`, and then gives `x` back or stores it in `@v`. On main (1d7b322c), with scarp and with Steep alike:

| `swap` reaches the binding by | `run` gives `x` back | `run` stores `x` |
| --- | --- | --- |
| nothing, it leaves the block alone | ok, `::Integer` | ok, `::Integer \| nil` |
| `blk.binding.eval("x = ...")` | untyped, for the string | untyped, for the string |
| `blk.binding.local_variable_set(:x, value)` | HOLE, `::Integer` for "s" | untyped |
| `blk.send(:binding).local_variable_set(:x, value)` | HOLE | HOLE, `::Integer \| nil` for "s" |
| `blk.public_send(:binding).local_variable_set(:x, value)` | HOLE | HOLE |
| `:binding.to_proc.call(blk).local_variable_set(:x, value)` | HOLE | HOLE |

The one stored row that is untyped is held for another reason: a call of `binding` is read as a way to write any instance variable. Nothing on main reads it as a way to write a local of another def, so the result rows are open in the plainest spelling.
The def here holds no collection, so this is not of the candidate: `verification/collection_lines/frame_cases.rb`.

The condition that closes it is about the frame, not about a list of spellings. A def's locals are its own unless its frame leaves it, and it leaves in two ways: the def reaches its own frame (`binding` or `eval` with no receiver, which main reads today), or the def makes a block, a lambda, or a proc, each of which carries the frame to whoever gets it.
For the second, the key is `Proc#binding`: where a text takes the binding of a value that is not self (`binding` with a receiver other than self or `Kernel`), or spells the name as a symbol or a string, every def that makes a block has no local the checker's type stands for. Where no text does, the app's code cannot reach such a frame.
That leaves the libraries a block is handed to. That none of them writes the caller's locals through it is taken for granted today and is written nowhere.

## Replay

Ruby 3.4.10, from a checkout of the head to judge, in its bundle:

```sh
bundle exec bin/probe PATH/cases.rb
bundle exec bin/probe PATH/frame_cases.rb
```

## Decision and next test

The candidate's claim holds with the six conditions. The cases are the test: run them on the candidate's head with its switch on before it is handed on.
The frame cases are a fault on main today: 14 rows of 24 read HOLE. They go to the reading of locals, with the condition above.

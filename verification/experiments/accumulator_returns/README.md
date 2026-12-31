# Returning a mutable argument

A method can return the same array it received and still violate a
string element contract. Treat binding stability and heap contents as
separate obligations.

In the Lean model a finite trace of actions ends with a read of the
result binding. The starting state is after argument binding, including
any evaluation of defaults. The trace includes any intervening calls and
stops at the selected return. The model assumes that control reaches
such a read and no later action overrides it.

* `returns_input` preserves identity if each action keeps the binding.
* `returns_typed` also needs the input reference to satisfy the heap
  predicate initially and each step to preserve that predicate.
* `after_reset` permits an arbitrary prefix when one action restores the
  predicate for every state and the remaining suffix preserves it.

The Ruby replay executes all 1,024 length-five plans of adding a fruit,
adding a quantity, clearing the array and returning early. Every result
is the input array. In 341 cases a quantity remains at exit. In 155
cases a quantity was inserted but a later clear restored the element
contract. The oracle considers only executed actions after the last clear.
Separate checks exercise fresh defaults and reflective reassignment of
the binding without a syntactic local write.

## How often does the shape appear?

The Prism scan on ddc4bde0d starts from 8,815 definitions. In 33 the last
statement directly reads a required or optional positional parameter.
Removing nested definitions, lambdas, rescue and ensure nodes and explicit
local writes or targets of the same name leaves 23. Requiring each explicit
return to read the same name at depth zero leaves 15. The scan consults
comments only after selection. All 15 have an adjacent signature comment.

Among these candidates, 11 use an optional result parameter, 12 contain a
call with the method's own name and 13 contain a possible mutator call on
the same receiver name. These overlapping groups are syntactic hints.
A name match cannot establish dispatch, binding stability, heap effects
or a gain in inferred signatures.

Run from the repository root.

```sh
(cd verification/lean && lean -E hasSorry ../experiments/accumulator_returns/Accumulator.lean)
ruby verification/experiments/accumulator_returns/replay.rb
bundle exec ruby verification/experiments/accumulator_returns/measure.rb
```

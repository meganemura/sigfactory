# A record that is read again

`order.reload` gives the record it is called on.

## What the gem ships

`reload` gives `self`. Active Record writes it in four modules, one of which only a model with `composed_of` has, and Active Storage in a fifth. `ActiveRecord::Persistence#reload` ends with `self`, and each of the others gives what `super` gives, with `tap` or as it is.

It raises where it cannot read the row, as for a record that was never saved, and no record is given then. So the type of a record read again is that of a saved one.

`lock!` gives the record too, but of a new record it gives one that is not saved, which the type would not say, so it stays untyped.

## What takes the types away

- Each `reload` stands on the ones of Active Record behind it. A definition of anybody else that answers the name ahead of `Persistence#reload`, as a gem's module on Active Record's base does, takes its type, and every other one falls with it, since `super` may then give what that definition gives.
- An app without Active Storage loads four of them or three, and the types stand on those.
- A text of the app that defines a method named `tap`, or a model that has one from Rails: a column, an association, a store's accessor, or `composed_of` of that name.

A model that writes `reload` itself has its own def in its own signature, which hides the module's.

## What Lean proves

`RecordReloads.lean` models a chain of defs, each of which gives the record, hands on what the next one gives, or raises.

- `a_chain_gives_the_record`: however long the chain is, it gives the record or raises.
- `a_strange_def_breaks_it`: one def that nobody read, anywhere in the chain, may give another value.

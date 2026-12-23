# Relation destroys

What `destroy_all` gives: `customer.orders.where(paid: false).destroy_all`.

## What the gem ships

The types are the ones the gem ships (`gives`), on a model's relation, its association relation, and the model's own object. It gives an Array of the model's records, the ones the relation loaded. A record whose destroy a callback halted is in it too, so the type says nothing of which rows are gone.

`destroy_by` is left out: the gem writes its arguments from the model's columns, so that a misspelled one is refused, and a member of a contract would write its own in their place.

A collection (`customer.orders.destroy_all`) is left out: its `destroy_all` asks its association, by another body.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record: `destroy_all`, which walks `records` and gives the list back, and the methods that load the records.
- `relation_destroys_conformance.rb` runs on the booted application. On tables of its own in memory, it runs it on each receiver, with rows, with none, where a callback halts each destroy, and inside the scoping of a collection.

## What Lean proves

`RelationDestroys.lean` models `each`, which gives the list it walks, and `tap`, which gives its receiver.

- `destroy_all_gives_the_records`: the result is the list of the loaded records, whatever `destroy` and `reset` do.
- `agrees_sound`: the checker that `certify` asks about takes the shipped types only where each names that list.

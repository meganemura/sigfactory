# Relation destroys

What `destroy_all` and `destroy_by` give: `customer.orders.where(paid: false).destroy_all`, `Order.destroy_by(paid: false)`.

## What the gem ships

The types are the ones the gem ships (`gives`), on a model's relation, its association relation, and the model's own object. Both give an Array of the model's records, the ones the relation loaded. A record whose destroy a callback halted is in it too, so the type says nothing of which rows are gone.

The arguments of `destroy_by` are the ones the gem builds from the model's columns (`registry:`), so a misspelled column is refused.

A collection (`customer.orders.destroy_all`) is left out: its `destroy_all` asks its association, by another body.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record: `destroy_all`, which walks `records` and gives the list back, `destroy_by`, which is `destroy_all` on `where`, and the methods that load the records.
- `relation_destroys_conformance.rb` runs on the booted application. On tables of its own in memory, it runs both on each receiver, with rows, with none, where a callback halts each destroy, and inside the scoping of a collection.

## What Lean proves

`RelationDestroys.lean` models `each`, which gives the list it walks, and `tap`, which gives its receiver.

- `destroy_all_gives_the_records`: the result is the list of the loaded records, whatever `destroy` and `reset` do.
- `destroy_by_gives_matching_records`: each record that `destroy_by` gives is one that the condition holds of.
- `agrees_sound`: the checker that `certify` asks about takes the shipped types only where each names that list.

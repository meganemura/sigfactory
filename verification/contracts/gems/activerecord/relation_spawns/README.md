# Relation spawns

The query methods that keep a relation a relation, whatever they are given: `Order.where(paid: true).limit(10).offset(5)`, `customer.orders.reverse_order`, `Order.unscoped`. A chain loses its type at the first method that has none, so a missing `limit` costs every read after it.

## What the gem ships

The types are the ones the gem ships (`gives`), for the classes Active Record makes for each model, and for the model's own object:

- `limit`, `offset`, `distinct`, `readonly`, `lock`, `strict_loading`, `reverse_order`, `references`, `having`, `unscope`, `annotate`, `excluding`, `without`, `with`, `with_recursive`, `except`, and `only` give a relation of the receiver's class. On a collection they give the association relation.
- `load` and `reload` give the relation itself, on a relation and on an association relation.
- The model's own object answers all of them but `reverse_order`, `with`, `load`, and `reload`, and gives a relation or an association relation: inside `customer.orders.scoping { ... }`, `Order.limit(1)` is an association relation.
- `Order.all` gives either of the two as well. `Order.unscoped` gives the relation, or what its block gives.

The arguments are untyped. Each sets a value of the copy or raises, and none changes which class comes back.

`group` is left out, since a type would name a relation that nothing groups. `extending` is left out, since what it is given may replace any method.

## Where it stays untyped

- A default scope of the model is not shown to give a plain relation, or an association that holds the model extends its relation.
- A collection with `disable_joins` holds the model, whose scope is a class of its own.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record: each method's `spawn`, the method that sets the value and ends with `self`, and, for a collection, the scope of its association. Rails 8.2 hands six methods their arguments through a method with an underscore (`_having!`), which a part of its own names.
- `relation_spawns_conformance.rb` runs on the booted application. On tables of its own, it runs each method on a relation, a query through a collection, a collection, one through another, and the model's class, with no scope open and inside the scoping of either class. It compares the class of the result, and the value the copy holds.

## What Lean proves

`RelationSpawns.lean` models the class of a relation, the open scope, and `spawn`.

- `copy_keeps`: a copy has the class of what it copies, also where the open scope is what is copied.
- `chain_keeps_class`: any number of query methods keep the class of the first relation.
- `classes_complete` and `agrees_sound`: the checker that `certify` asks about holds each shipped result to every class that some open scope gives.

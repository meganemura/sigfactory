# Relation reads

What app code asks a relation for most: its records as an Array, how many there are, and whether there are any. `customer.orders.to_a`, `Order.where(paid: true).count`, `order.line_items.any?`.

## What the gem ships

The types are the ones the gem ships (`gives`), for the relation class, the association relation class, and the collection class that Active Record makes for each model, and for the model's own object:

- `to_a`, `to_ary`, and `records` give an Array of the model's records.
- `count`, `size`, and `length` give an Integer. `count` also takes a column, or a block that it runs on the records.
- `empty?`, `any?`, `none?`, `one?`, and `many?` give true or false. All but `empty?` take a block, and `any?`, `none?`, and `one?` a pattern.
- The model's own object answers `count`, `any?`, `none?`, `one?`, and `many?`, through the delegate line of `ActiveRecord::Querying`.

`to_a` is an alias of `to_ary`. Ruby names the line of `def to_ary` as the place of both, so the gem reads the `alias` statement of the same file as what defines `to_a`.

## Where it stays untyped

A grouped relation counts by its group: `Order.group(:status).count` is a Hash. `group` gives no type, so what follows it is untyped. The gem also leaves `count` and `size` of a model untyped, with the reason that `sigfactory untyped` lists, where a relation that the signatures name with no group may have one:

- A default scope of the model, or the scope of an association that holds it, may group.
- A checked file calls `group!`, `regroup!`, `group_values=`, `scoping`, or `current_scope=`.
- A checked file gives `merge!` what `group` gives, or calls a class method on it. `Order.group(:status).total` runs `def self.total = count` in the scope of the grouped relation (`lib/sigfactory/rails/grouped_scopes.rb`).

Where such a scope may also select, a record can hold a part of its columns, so `to_a`, `to_ary`, and `records` stay untyped, as the finders do. Where an association, a scope, or the model's own `all` may extend the relation, every read stays untyped.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record, from each read down to the query's rows (`exec_queries`, `instantiate_records`) and to the cast of the count (`type_cast_calculated_value`, which ends with `to_i`). A collection reads its association's target, or counts with the association's scope.
- `relation_reads_conformance.rb` runs on the booted application. On tables of its own, it runs each read on a relation, a collection, a collection with a counter cache, one through another, and a query through a collection, each loaded and not, on rows and on none, and on the model's class.

## What it assumes

- No code runs a read inside the scoping of a grouped relation that the checked text does not show.
- The limit a relation holds is the Integer that `limit` makes of its argument.

## What Lean proves

`RelationReads.lean` models a relation as its rows and, where it is grouped, the value of the group of each row.

- `ungrouped_kind`: for every relation that nothing groups, each read gives a value of the kind the contract writes.
- `grouped_count_is_no_number`: the count and the size of a grouped relation are no number, so the condition is needed.
- `limited_answers`: `one?` and `many?`, which count at most two rows, answer as if they counted them all.
- `agrees_sound`: the checker that `certify` asks about holds each shipped result to the kind the model gives.

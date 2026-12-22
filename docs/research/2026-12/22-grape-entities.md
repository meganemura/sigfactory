# Does the object answer what the entity exposes?

2026-12-22. A Grape API answers with `present order, with: OrderEntity`. The entity lists names, and [grape-entity](https://github.com/ruby-grape/grape-entity) sends each one to the object. A name the object does not have is a `NoMethodError` at the first request that reads it, and no checker sees it, because the name is a symbol in another file.

The page was first the rule on paper. An attack on it found requests that work and would have been refused, and [What the attack changed](#what-the-attack-changed) says what became of them. The rule below is the one the code follows, behind `Sigfactory.grape_check_entities = true`.

## The shape

The booted app holds each entity's exposures as objects (`Entity.root_exposures`). sigfactory writes one RBS interface per entity, with a method for each name the entity surely reads:

```rbs
interface _OrderEntity
  def id: () -> (::Integer | nil)
  def customer: () -> (_CustomerEntity | ::Hash[untyped, untyped] | nil | _Many[(_CustomerEntity | ::Hash[untyped, untyped] | nil)])
end
```

`present` on an endpoint then has overloads for each entity: the object is `_OrderEntity`, or answers `to_ary` with an array of them, or is a `Hash` or nil. The checker does the rest, through locals, relations, and nested entities (`using:`). An untyped object passes. A trial by hand on a small project refused the six wrong calls and passed the seven right ones.

No value gains a type. The rule only adds findings, so its one way to be wrong is a finding on code that works.

## Which names are surely read

A name is in the interface when all of these hold, read from grape-entity 1.0.4:

- **E1.** The exposure reads the object: a plain one, one with `format_with`, or one with `using:` over a plain one. An exposure with a block of its own does not read the name.
- **E2.** It has no condition (`if`, `unless`, or one from `with_options`), and neither does a nesting exposure around it. `expose_nil: false` reads the name to decide, so it is no condition here.
- **E3.** It is not `safe: true`.
- **E4.** No later exposure at the same place has the same key, since the last one can take the place of the others unread. A key made by a proc may be any key.
- **E5.** The entity answers the name with no method of its own (`respond_to?(name, true)`). This leaves out `label` where the entity has `def label`, and also each private method of `Kernel`, such as `format` and `test`.
- **E6.** No class of the app defines the name as a private method. The entity reads with `send`, so a private method works, and an interface would refuse it.

## Which entities and calls

- **C1.** Every method that `Grape::Entity` defines is still its own on the entity, as the booted app says: `represent`, `serializable_hash`, `options`, `to_json`, and all the others. The entity does not call `present_collection`, which wraps the objects in a hash.
- **C2.** The endpoint's `present` is Grape's own, not a helper's, and no API of the app has a formatter of its own or a format, such as `txt`, that reads no entity.
- **C3.** The text of the call names the entity: `present` is called with no receiver or on `self`, the nearest constant of the name `with:` gives is an entity, and no argument sits in a splat. Overloads cannot say "pass where the entity is not known", so `sigfactory check` drops the refusal of every other call. A plain `steep check` still shows those.
- **C4.** A call with `only:` or `except:` passes, since those names may stay unread.
- **C5.** A `Hash` passes: the entity reads its keys. An `OpenStruct` passes: it answers any name. Both may be in a list or under `using:` too.
- **C6.** A list of lists passes where the inner lists fit. The entity would not flatten them, but `flat_map` over relations does, and its signature in RBS says that it keeps them.

- **C7.** A class whose objects answer names in `method_missing` passes, as a `SimpleDelegator` or a record with `delegate_missing_to` does. The booted app says which classes those are. Active Record's own `method_missing` does not count, since it answers only attributes. The type of the object is read through lists and unions, and through the block of a `map` in the argument.
- **C8.** A record passes for a name that a query of the app may give it. `select("orders.*, 3 AS extra")` makes `extra`, which no table has. The names are the words of each string and symbol handed to `select`, `from`, `joins`, `pluck`, `find_by_sql`, and the like, and of each string that holds `AS` or `SELECT`. `customers.*` stands for the columns of that table, and in `"3 AS #{s}_count"` every name with that ending counts. SQL needs no `AS`, so in `"orders.*, 3 #{name}"` the expression is a name too. The rule therefore lists what it can read in the arguments of `select`, `reselect`, `find_by_sql`, and `as`: literals, lists, a local or a constant whose every value the texts show, and a `map` over a block. An expression inside a text counts for one value where its item gives a name of its own (`#{sum} AS total`, `#{table}.id`). Any other argument, and any other expression in the list, stands for any name, so one such query leaves every record in the app unchecked. Files under `db/`, `test/`, and `spec/` do not count, since no request runs them.
- **C9.** Where the entity presents a name with another entity (`using:`) and the object is no record, or a method of the record gives the value, the refusal is dropped, since nothing here knows what that method gives.

These forms work and are still refused, all rare: a method defined on the one object, by `extend` or `def object.name`; `body` or `return_no_content` after `present`; an object that `respond_to?` narrowed; a list built inside the argument from an empty `[]`, as in `each_with_object([])`; and an object of a child class or of one class of a union, where a plain call of the name would be refused too.

## Documented types

`documentation: { type: Integer }` says what the API's readers will get. Nothing checks it at run time, so a wrong one is a wrong document and no crash. The rule holds a plain exposure, with no `format_with`, `using:`, or `default:`, to what its value looks like in JSON:

| Documented | The method may give |
|---|---|
| `Integer` | `Integer`, a duration |
| `Float`, `Numeric` | `Numeric`, a duration |
| `BigDecimal` | `Numeric`, `String` |
| `String`, `Date`, `DateTime`, `Time` | whatever Rails writes as text: a string, a symbol, a date or a time, a `BigDecimal`, a URI, a range, and a few more |
| `Boolean` | `true`, `false` |

A nil always passes, since the documentation has no word for it. An object of a class of the app that defines `as_json`, `to_json`, or `to_hash` always passes, since it says itself what it looks like. A type may be written as a class or as its name in a string. Any other type, and `is_array: true`, holds the name to nothing.

## What the attack changed

78 calls ran through a real API and through both checkers. The first rule refused 39 that worked.

- A list may hold hashes and nil. The first interface took a list of one kind of object alone.
- C3 was "a call whose entity the checker does not know passes". No overload says that: a variable, a union of two entities, and a splat were all refused. The text of the call decides it now.
- C1 named seven methods. An entity with its own `options` or `to_json` got past it.
- A proc as the key, and a format that never reads the entity, were missing.
- The list for a documented `String` was too short.

The code was then attacked with 153 calls in a booted Rails app, then with 53 more, and then with 94 in the forms people usually write, where the empty list was the one wrong finding left. C7 to C9, the call on `self`, and the nearest constant came from that. Each finding on a `present` that works is now one of the rare forms above or a documented type that is wrong.

## How it was checked

`verification/grape/entities_conformance.rb` presents, for each of 24 entities and each name, an object that lacks that name alone. A name the rule gives must make the request fail. On grape-entity 1.0.4 with Grape 2.0.0, 3.3.7, and 4.2.3 it held 48 names, and none was wrong. 11 cases that fail are left out: exposures that share a key, a condition that held, and entities with a method of their own.

## What it gives on a real app

doubtfire-api has 55 entities and 145 lines that present an object with one. The first run reported one of them, and it was wrong: `unit.task_definitions.flat_map(&:task_prerequisites)`. C6 came from it, and the rule now reports nothing there.

To see whether it finds a mistake, one name of the entity for campuses was misspelled. Four lines present a campus with that entity. The check reported one of them, `present result` after `Campus.create!`, and named the model and the name. The other three present what `Campus.find` and `Campus.all` give, which is untyped in that app, so they pass. The rule finds as much as the types of the objects let it.

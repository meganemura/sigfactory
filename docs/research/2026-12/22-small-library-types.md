# Types of small library methods

Application code calls the same few library methods again and again: `response.headers`, `Time.current`, `Time.zone`, a class's `arel_table` and `connection`, and a relation's `arel`.
Their results were untyped, and so was each call on them.
Each has a type now, with `sigfactory rbs` as it is, where the booted app and its code show that it holds.

## What each type stands on

| Method | Type | Untyped where |
| --- | --- | --- |
| `Response#headers`, a controller's `headers` | the class that Action Dispatch makes | the code writes the response's `@headers` or calls its writer, or may make a subclass of the response |
| `Time.zone`, `Time.current` | `ActiveSupport::TimeZone`, `ActiveSupport::TimeWithZone` | the app boots with no default zone, a class inherits from `Time`, the code calls `zone_default=`, or it writes the zone past `Time.zone=` |
| `now` and `at` of a zone, and `Time.current` through `now` | `ActiveSupport::TimeWithZone` | the code may give a zone a `now` of its own |
| `arel_table`, `arel` | `Arel::Table`, `Arel::SelectManager` | the code writes the variable |
| `connection` of a class | the adapter class | the configurations name more than one adapter, or the code connects to a database that the text does not name |

## Counterexamples that changed the rules

- A controller's `headers` reads the variable of the response. A write of the response's `@headers` took the type from `response.headers` and left it on `headers`. The second now falls with the first.
- `Time.use_zone` sets any object that is a `TimeZone`. A subclass that defines `now`, or a zone with a singleton `now`, gives any value, and `Time.current` passes it on. The gate read only the default zone. The types of a zone's readers now also ask the checked code for a definition of `now` and of what it calls.
- A write of a controller's own variable could take a type from a library's class that has one of the same name, since the superclasses of a library's class were unknown to the rule. Two classes share no object when all their superclasses are known and neither inherits from the other, and the booted app names those of a library's class.
- `Time.with(zone_default: nil) { … }` calls `zone_default=` by a keyword. Each writer that sigfactory asks the code for now counts such a keyword as a call, and a splat as a call of any writer.
- A subclass of `ActionDispatch::Response` whose `initialize` leaves `super` out, or reads before it, has nil headers. A subclass of `Time` has no default zone of its own. The booted app and the app's texts now have to hold no such class.

## Left out

Two more readers had a type in an earlier form of this change, and a counterexample took each away.

- `flash.now` gives what `FlashNow.new` gives, once for a flash. The gate read the writers of the variable and not the `new` of the class, which an app can define again.
- The `record` of an `ActiveRecord::RecordInvalid` is nil where the code makes the error with no record. The gate let the class stand as the argument of a call that makes no error, such as `retry_on`, and knew the call by its name alone. A method of the app with that name can raise the class.

Each can come back when its rule asks who answers the call, and not how it is spelled.

## Measured

Calls with a typed receiver, over the whole app with types from bodies on, checked with scarp, on the app's own Ruby (4.0.6, and 3.4.10 for Writebook):

| App | Before | After | Calls |
| --- | --- | --- | --- |
| Campfire | 670 | 726 | 2,526 |
| Writebook | 582 | 585 | 1,480 |
| Lobsters | 2,631 | 2,690 | 5,535 |

No call lost its receiver's type.
Campfire keeps `Time.current` untyped: a test gives a class a method under a computed name, which may be `now`.
The 52 probe rows of `test/probes/library-types`, each run with Steep and scarp on a booted shop, hold no type that a value breaks: 12 types hold, and 40 stay untyped, where the code breaks the premise or the reader is left out.

## Next

`session` has another class on Rails 8.2 (`ActionDispatch::Http::Session`), so one written type does not hold for both versions.
A type of it has to name the class that the booted app has.

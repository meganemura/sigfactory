# Types of small library methods

Application code calls the same few library methods again and again: `response.headers`, `flash.now`, `Time.current`, `Time.zone`, a class's `arel_table` and `connection`, a relation's `arel`, and the `record` of a failed `save!`.
Their results were untyped, and so was each call on them.
Each has a type now, with `sigfactory rbs` as it is, where the booted app and its code show that it holds.

## What each type stands on

| Method | Type | Untyped where |
| --- | --- | --- |
| `Response#headers`, a controller's `headers` | the class that Action Dispatch makes | the code writes the response's `@headers` or calls its writer |
| `flash.now` | `ActionDispatch::Flash::FlashNow` | the code writes its variable |
| `Time.zone`, `Time.current` | `ActiveSupport::TimeZone`, `ActiveSupport::TimeWithZone` | the app boots with no default zone, or the code calls `zone_default=` |
| `now` and `at` of a zone, and `Time.current` through `now` | `ActiveSupport::TimeWithZone` | the code may give a zone a `now` of its own |
| `arel_table`, `arel` | `Arel::Table`, `Arel::SelectManager` | the code writes the variable |
| `connection` of a class | the adapter class | the configurations name more than one adapter, or the code connects to a database that the text does not name |
| `RecordInvalid#record` | `ActiveRecord::Base` | the code makes this error itself, or hands the class on |

`RecordInvalid.new` takes no record, so the record is nil in an error that the app makes that way.
The type is given only where each use of the class in the app's code is one that makes no error: `rescue`, `===`, `include`, and an assertion.

## Counterexamples that changed the rules

- A controller's `headers` reads the variable of the response. A write of the response's `@headers` took the type from `response.headers` and left it on `headers`. The second now falls with the first.
- `Time.use_zone` sets any object that is a `TimeZone`. A subclass that defines `now`, or a zone with a singleton `now`, gives any value, and `Time.current` passes it on. The gate read only the default zone. The types of a zone's readers now also ask the checked code for a definition of `now` and of what it calls.
- A name in a text that is not UTF-8 stopped the check of `RecordInvalid`, so no app got the type. The check now compares the whole name.
- A write of `@record` in a controller took the type from the error, since the superclasses of a library's class were unknown to the rule. Two classes share no object when all their superclasses are known and neither inherits from the other, and the booted app names those of a library's class.

## Measured

Calls with a typed receiver, over the whole app with types from bodies on, checked with scarp, on the app's own Ruby (4.0.6, and 3.4.10 for Writebook):

| App | Before | After | Calls |
| --- | --- | --- | --- |
| Campfire | 670 | 737 | 2,526 |
| Writebook | 624 | 641 | 1,480 |
| Lobsters | 2,631 | 2,703 | 5,535 |

No call lost its receiver's type.
Campfire keeps `Time.current` untyped: a test gives a class a method under a computed name, which may be `now`.
The 36 probe rows of `test/probes/library-types`, each run with Steep and scarp on a booted shop, hold no type that a value breaks: 14 types hold, and 22 stay untyped where the code breaks the premise.

## Next

`session` has another class on Rails 8.2 (`ActionDispatch::Http::Session`), so one written type does not hold for both versions.
A type of it has to name the class that the booted app has.

# Forwarded time methods

The methods of `Time` that an `ActiveSupport::TimeWithZone` answers without a def of its own, as `Time.current.monday?`, `order.placed_at.beginning_of_day`, and `Time.zone.now.round`.

## What the gem ships

A `TimeWithZone` defines the readers of a time itself and sends every other name to the `Time` of its zone's clock, in `method_missing`.
So sigfactory declares each public method of `Time` that the class does not define as a public one, with any arguments, any block, and an untyped result, wherever it writes the class.
Reflect reads the names in the booted app (the expansion `forwarded_time_methods`), so a method that a gem or the app adds to `Time` is among them.
A misspelled name is still refused: `Time.current.mnday?`.

The names are declared also where a body below is not the reviewed one, with the reason in `sigfactory untyped`. The declaration says that the call is answered, and gives no type.

## What it leaves out

- `method_missing` calls `__send__`, so a zoned time answers the private methods of `Time` too, such as `first_hour` of Active Support's calculations, and `puts`. Code that calls one on a zoned time does so by mistake, so they stay undeclared.
- A name that is no plain method name with an optional `?` or `!`, such as an operator or a writer, has no form in the expansion. The operators of `Time` are defined on `TimeWithZone` or come from `Comparable` and `Object`, and the conformance sees that no public name of `Time` is missing.
- An app whose RBS collection declares `ActiveSupport::TimeWithZone` keeps the collection's declaration, which names the methods it knows.

## What it stands on

- The marker lines of `stands_on` in the locked Active Support: `method_missing` sends the name, its arguments, and its block to `time`, and `time` gives the `Time` of the zone's clock.
- `forwarded_time_methods_conformance.rb` calls each name that Reflect reads once, on a zoned time whose `Time` is an object that keeps what it was sent. It sees that each call arrives with its arguments and its block, and that `TimeWithZone` defines every other public name of `Time`. It also calls a few names on a real time, and asks which ones went through `method_missing`.

## What Lean proves

`ForwardedTimeMethods.lean` models who answers a call with a receiver: the class's own public method, its `Time`, or no one.

- `declared_is_answered`: each declared name is answered by the `Time`.
- `raises_undeclared`: a call that raises is of a name that is not declared.
- `left_out_is_private`: an answered name that is left out is a private method of `Time`.
- `agrees_sound`: the checker that `certify` asks about holds each answer the conformance saw to the model.

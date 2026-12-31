# Does a parameter that an instance variable keeps take the type of the place that the variable is handed on to?

## What is unsure

```ruby
class QrCodeFile
  def initialize(base) = @base = base
  def path = File.join(@base, "blob")
end
```

`path` hands `@base` on to `File.join`, unchanged. The goals give a parameter the type of such a place where every run of the body only hands the value on. Here no run of `initialize` does: another method hands it on, and perhaps never runs. The goals allow an interface of what the object needs, and say nothing of a class there.

## What the code does now

`base` stays `untyped`. A type of a place (`Needs::WANTED`) is dropped from what is asked through a variable, in `Needs`.

## Size

At be002da8, 27 of CodeTriage's 39 stored parameters and 41 of Campfire's 54 are left for all reasons together.

Measured on 2026-12-31 across `app/` and `lib/` of the four target applications for single-write stored parameters (`@x = param`, 82 total): 9 are only handed on as call arguments without any direct receiver call (`@x.foo`): Writebook 1, Campfire 3, CodeTriage 4, and Lobsters 1. That is an upper bound before filtering for whether the callee's argument slot has a known type.

## What would settle it

- `verification/interface_parameters/StoredHandedOn.lean` proves the object-level theorem (`same_as_the_callee_on_object`: `KeepsTrace T trace v ↔ T v` on any trace that invokes a handing method) and the counterexample (`never_called_is_not_enough`: constructing the object without calling the handing method satisfies `KeepsTrace T trace v ∧ ¬ T v`).
- A word of the goals on whether the weaker statement, that the object needs it, may name a class.

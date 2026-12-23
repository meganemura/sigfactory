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

Not measured for this form alone. With `SIGFACTORY_STORED_PARAMETERS=1`, at 7efbe151, 27 of CodeTriage's 39 stored parameters and 41 of Campfire's 54 are left for all reasons together. A count of the reads `call(@x)` whose place has a type, in classes that do nothing else with `@x`, would measure it.

## What would settle it

- The theorem of `verification/interface_parameters/HandedOn.lean` for an object: no method of the class does anything else with the variable, and nothing else reads it.
- A word of the goals on whether the weaker statement, that the object needs it, may name a class.

# How can a plain gem keep observed nil inputs without narrowing its constructor?

## What is unsure

A gem can call its own constructor with an integer while a consumer calls
it with another value. The gem's calls cannot bound the parameter type.
They can still establish that a particular value reaches the constructor.

```ruby
require "cgi"

class Box
  def initialize(value) = @value = value
  def value = @value
  def encoded = CGI.escapeElement(value)
end

Box.new(nil)
Box.new("text")
```

`Box.new(nil).encoded` returns nil. Leaving the constructor parameter
open can hide the nil argument from the result rule and make it write
`String` for `encoded`.

## What the code does now

The text-mode inference rounds can use calls to `new` as evidence for
parameters of `initialize`. The leak check also uses those calls to
locate flows into handwritten signatures, including dynamic sends and
defaults.

## Size

In one plain gem, calls inside the gem produced an integer parameter,
an integer instance variable and reader, and a boolean result from
comparing the value. External calls exercised with a decimal and a
comparison that returns a symbol exposed four wrong places.

In the nil-argument probes, leaving the constructor open exposed three
new wrong result types with scarp. The cases use `Date#===`,
`CGI.escapeElement`, and `CGI.unescapeElement`. All return nil for the
tested runtime path.

## What would settle it

The constructor must accept the values its public entry point accepts.
Keep evidence of observed nil inputs available to any downstream rule
that needs it, even when those calls give no upper bound on the input.
Preserve the locations reported for handwritten signatures and check
the three nil-argument probes with both checkers.

# May sigfactory take it that a data file names no class of the application?

## What is unsure

A YAML text can name a class, and Psych then builds an object of it without `new` and writes its instance variables:

```ruby
YAML.load_stream(file) # --- !ruby/object:Shelf { size: big }
```

Almost no data file does that for a class of the application, and the Ruby text does not show what the file holds.
A type of a constant already stands on a premise that sounds alike (`LiteralConstants::PREMISE`): no value from outside is a name of a constant or a method, or code.
That premise is about a value that would let anyone run code. A tag in a YAML text is a use that Psych documents, so an application may do it on purpose, and the goals name no premise on the application's own data.

## What the code does now

It takes nothing for granted. `Loaders` counts each loader that may build any class, and the instance variables that such an object could hold are untyped.
A loader that permits no class, such as `YAML.safe_load`, or that names the classes it permits, counts for those alone.

## Size

One line, `YAML.load_stream(file)` in a Rake file of Lobsters, holds 72 of its untyped instance variables at f0897eeb0, tests not checked, and some of the attribute readers that return them.
The other three target applications have no such line.

## What would settle it

A reading that shows what the loaded text can hold, as when the file is one of the repository and holds no tag. In Lobsters the file is a dump that another task writes and that the repository does not hold, so no reading of the code alone shows it.
A decision on the goals that allows the premise would settle it too. It would then be printed by `sigfactory assumed`, and an application could take it back.

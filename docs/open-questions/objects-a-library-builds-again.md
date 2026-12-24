# May a library build another object of a class from one that the application hands it?

## What is unsure

A parameter of `initialize` takes its type from what the application passes to `new`.
A library that gets an object can build another one of the same class, and pass what it likes:

```ruby
class Box
  def initialize(held) = @held = held
end

Gone::Tool.run(Box.new("a")) # in the library: `given.class.new(1)`
```

The text shows the object that goes to the library, and not what the library does with its class.

## What the code does now

Where the text hands on the class itself, as `config.middleware.use Box` does, the parameters of its `initialize` stay untyped (`HandedClasses`).
Where it hands on an object, they keep the type that the application's own calls give.
So `held` is `::String` in the example, and wrong if the library does what the comment says.

Ruby and Rails do this in a few known places, such as `dup` and `spawn`, which run no `initialize` with values of their own.
No case with a library of the four target applications (CodeTriage, Writebook, Campfire, Lobsters) is known.

## What would settle it

A reading of the loaded libraries for `x.class.new` and `x.class.allocate`, with the methods that reach them, as `NameDefiners` reads the ones that define a method by a name.
A call of the application that hands an object to one of those would keep the `initialize` of its class untyped.

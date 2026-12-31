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

## Size

Read on 2026-12-31, on Ruby 3.4.8, with Prism, over the 6,124 Ruby files under `lib` of the gems installed on one development machine (81,173 defs).
A rebuild is `x.class.new` or `x.class.allocate`.
343 defs in 168 files have one.
None is `allocate`.
In 16 defs in 14 files the receiver is a parameter of the def, or of a block around the call.
12 of those 16 pass at least one argument to `new`.
4 pass none.
A scan that counts only the parameters of the def finds 12 defs in 10 files.
The other 4 are parameters of a block.

Some of the 12 that pass an argument pass a value the text does not show to be a field of the original object.
The value is another parameter, or a value built from one.

The four applications measured for this question were read from source on the same day, without a boot.
Each of the four sets `config.filter_parameters`.
Their source writes 3 calls of `ParameterFilter#filter` or `ParameterFilter#call`.
1 of those calls passes a Hash literal, 1 passes request parameters or `params`, and 1 passes neither.
None of the four defines a class whose written superclass name ends in `Parameters`.
None of the four mentions `Diff::LCS`.

On the installed Action Dispatch 8.1.4.1, `filtered_parameters` calls `parameter_filter.filter(parameters)`.
`ActiveSupport::ParameterFilter#filter` calls `call` when filters are present, and `call` does `params.class.new` with no arguments.
Two of the four locks name an Active Support revision from the Rails git source, and that revision was not read.

## What would settle it

A reading of the loaded libraries for `x.class.new` and `x.class.allocate`, with the methods that reach them, as `NameDefiners` reads the ones that define a method by a name.
A call of the application that hands an object to one of those would keep the `initialize` of its class untyped.

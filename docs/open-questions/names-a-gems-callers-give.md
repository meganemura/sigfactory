# May the methods of a gem get types from their bodies while the gem runs names that its callers give?

## What is unsure

A gem such as Active Support runs names and code that come from outside its text.

```ruby
def try(*args, &block)
  public_send(*args, &block)
end
```

Nothing in the text says which name `args` holds.
It may be `define_method`, or a method that runs a string of code, so the call may replace any method of the gem.
Almost no caller does that, but the goals ask for a type that is true of every value, and no premise says that callers leave these names alone.

## What the code does now

Each such place counts as a definition of any name on any class (`Redefined`), so every method that it may reach stays `untyped`.

## Size

Measured on the 12 gems of Rails 8.1.4.1, read together as one plain project, with `Sigfactory.infer_types = true`:

- 0 of 16,700 methods get a type from their body.
- 58 places may run a definer under any name.
  With those 58 calls taken out of a copy of the text, 1,187 places are left that may define any name on any class.
  823 of them are calls of a name that the text may make an alias of a definer, such as every name that starts with `default_` or `original_`.
  Most of the others are strings of code, blocks that a caller gives, and sends of a computed name.
- Read one by one with their part of the 58 places taken out, Active Model, Active Job, Action View, and Active Support still get 0 types.
- With every such rule switched off, which is not sound, 1,105 of 14,913 methods of 11 of the gems get a type.

The four Rails applications that sigfactory is measured on have no place of the first kind in their own code.

## What would settle it

A decision on the goals: a named premise for gems, that no caller of a gem hands it the name of a method that defines methods or runs code.
Its types would then be listed under that premise.
Without one, the methods of a gem get their types from contracts, whose premises are checked in the booted application.

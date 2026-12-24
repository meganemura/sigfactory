# May a value with no type be taken for a list because of the name of the method that gave it?

## What is unsure

`order.lines.prepend(line)` adds to a list, and `Order.prepend(Late)` puts a module ahead of every method of `Order`.
Where the receiver has no type, the name of the method that gave it decides: `lines`, `map`, `keys`, and the like give a list, a hash, or a string on every object of Ruby and Active Support that has them.
An object that answers any name can give a class instead:

```ruby
OpenStruct.new(lines: Order).lines.prepend(Late)
```

The same holds for `method_missing` and for `define_singleton_method` with a name that the code computes.

## What the code does now

`ListPrepends` (`lib/sigfactory/names/list_prepends.rb`) takes such a call for one that adds to a list, unless a text of the app defines or spells the name of the method.
`Order` keeps its types there, though `Late` may answer ahead of it.
The other way takes the type of every method of an app for one `rows.to_a.prepend(row)`.

## Size

In six Rails applications one `prepend` stands behind one of the names, `scope.to_a.excluding(one).prepend(one)`, and it adds to a list.

## What would settle it

An application whose code reads a class from an `OpenStruct`, or from another object that answers any name, by one of these names, and prepends a module to it.

# May a library send a name that one of its files makes and another holds?

## What is unsure

A library may call a class method of the application by a name that no line of it shows.

```ruby
module Actions
  def self.default = :load
end

def go(page, rows)
  name = Actions.default
  page.send(name, rows)
end
```

Nothing where the call stands says which name it runs, and the same is true of a name that comes in an argument, an option, or an object.
Taking each such call for one of any name takes the type of nearly every class method's parameters away, since most applications have a library with such a call.

## What the code does now

`LibraryCalls` counts a name that a library's file writes where a send may run it, one that a constant, a global, or a class variable holds in any file (`LibraryValues`), and one that a method of a constant gives in the arguments of the send itself, as `page.send(Actions.default, rows)` does.
A name that such a method gives to a local, a block, or a pattern first is not followed, and neither is one handed on as a block, as `rows.each(&Actions.default)`.
That is the one side here that is not the safe one: a library that calls so may pass a value that the written type does not hold.

## Size

With `&Actions.default` counted, 326 of the 330 methods that get a type from their body in Campfire lose it, for blocks such as `&Base.field_error_proc` in Action View.
Of the 3,573 Ruby files of the gems of one development bundle, 199 hold a send that the rule reads for a name a constant's method gives.
On 2026-12-31, a Prism scan of 6,124 Ruby files of installed gems found 528 `send` / `public_send` / `__send__` calls with a local variable as the first argument, of which 2 (in 2 files, 0.03%) came from `name = Const.method(...)` in the same def.
No call of the form above that reaches a method of a target application is known.

## What would settle it

A count, over the gems of the target applications, of the sends whose name comes from a local that a method of a constant gave, and the parameters that lose their type when each of them counts.

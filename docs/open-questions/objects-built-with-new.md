# May sigfactory take it that the objects of the application's classes are built with `new`?

## What is unsure

A variable that `initialize` writes is never nil in an object that `new` built.
Ruby has other ways to build one, and some of them name no class:

```ruby
class Crate
  def initialize = @size = 1
  def size = @size
end

loader.public_send(name, Crate) # may be Crate.allocate
```

Almost no application does that, and the text does not show that this one does not.
The goals say that what is written is true of every value, and they allow a named premise on what a library does. They do not name one on the application's own code.

## What the code does now

It takes nothing for granted. `Assigned::Code#built_by_new?` reads what each such place can reach, and where one may build an object behind `initialize`, the variables of the classes it reaches are `| nil`.
A switch that took the premise, `SIGFACTORY_BUILT_WITH_NEW`, is gone: it was off, and it stood on nothing that could be shown.

## Size

Nothing on the four target applications (CodeTriage, Writebook, Campfire, Lobsters) at 703a82790: with the switch on, the signatures and the lines of the check were the same as without it.

## What would settle it

A reading of the places left that shows what each can reach, as was done for load hooks, `try`, and names that callers give a parameter. A place that no reading settles keeps its `| nil`.

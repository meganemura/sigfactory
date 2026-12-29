# May a type stand on a block or a module that a user of a gem passes in?

## What is unsure

A gem can run code that its user hands to it:

```ruby
class Step
  def title = "plain"
  def label = title                     # String, unless the block below changes it
end

def self.configure(step, &block) = step.instance_exec(&block)
def self.mix(object, given) = object.extend(given)
```

Decided on 2026-12-27: code from outside the project changes no type, and a block or a module that a user passes in is such code. `sigfactory assumed` prints that premise (`ClosedWorld::OUTSIDE`), and a `load` of a path that no text settles stands on it as a `require` does.
Some callers stand in the project's own texts, tests included, and those get no premise.

This is not about a project that defines methods by names it computes (`define_method(name)`). There the text shows the code that may replace a method, and the guard has to stay.

Decided on 2026-12-28: code that the project puts together from strings before it runs it is taken the same way. A program has more ways to make a string than a reader can list, and a `require` of such a file was read so before. A string that holds the code as it is written still counts for its names (`WrittenCode`), and `sigfactory assumed` prints each line that runs a file by a computed path (`ComputedFiles`).

## What the code does now

For the types from the code of methods (`Redefined.from_bodies`), a place that runs a block it is passed, or extends an object with a module it is passed, is no definition by itself. What the texts hand in counts instead:

1. Each block, lambda, and proc of the texts counts as code that may run on any object, whatever method takes it: its defs, its aliases, its definers, its writes of instance variables, and its calls of a private method.
2. Each module of the texts that code names as a value may be on any object, with the methods that it shows.
3. A module of a library that a text hands on (`mix(order, Comparable)`) shows no method, so any name may be one of them, and every type goes (`LibraryModules`).
4. A symbol that may be made a block (`hand(order, &name)`) has to be shown to name no method that defines others (`BlockSymbols`). It is followed through the members of a `Data` too (`DataMembers`).

The types that sigfactory ships do not stand on this: their premises read such a place as before.

## Size

Measured on main 35c1a999d, with scarp, on a public gem of 6,701 places whose own signatures were taken away. It loads a settings file of its user, runs blocks that its user registers, and extends an object with modules that its user names.

| What is taken away | Class or value | Interface |
| --- | --- | --- |
| nothing | 0 | 0 |
| the two lines with `load` | 0 | 0 |
| the guards for all code from outside (`load`, blocks, modules) | 0 | 0 |
| the guards for the gem's own calls by a computed name | 0 | 0 |
| the guards for the code from outside, with the gem's six calls by a computed name written out in a copy, and its own three `extend`s of a named module read as known | 598 | 942 |

So `load` was the reason that was printed, and one of three that each hold every type alone. `load`, the blocks, and the modules now stand on the premise, and the names of the gem's `send` from a literal table (`actual.send({ "at-least" => :>= }[compare], expected)`) are read (`TableSends`). With all of it the copy derives 565 classes or values and 899 interfaces of its 6,701 places, where it derived none (2026-12-28). The results are the ones of the trial but for 30, which a string of code in the tests may define.

Settings that only call the gem, or define names of their own, broke no type in the cases tried. A subclass that overrides a method, a class opened again, and a variable written with `instance_eval` did. The same files break the same types on main where the gem has no `load`.

## What would settle it

A gem whose users do change its types by a block or a module, found with the types held against runs of the code that uses the gem. The premise then needs a line that the author of the gem writes for one method, in place of `Sigfactory.does_not_hold` for all of them.

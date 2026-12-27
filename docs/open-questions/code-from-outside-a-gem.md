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

Decided on 2026-12-27: code from outside the project changes no type. `sigfactory assumed` prints that premise (`ClosedWorld::OUTSIDE`), and a `load` of a path that no text settles stands on it as a `require` does.
A block or a module that a caller passes in is another matter, since some callers may stand in the project's own texts, and those get no premise.

This is not about a project that defines methods by names it computes (`define_method(name)`). There the text shows the code that may replace a method, and the guard has to stay.

Decided on 2026-12-28: code that the project puts together from strings before it runs it is taken the same way. A program has more ways to make a string than a reader can list, and a `require` of such a file was read so before. A string that holds the code as it is written still counts for its names (`WrittenCode`), and `sigfactory assumed` prints each line that runs a file by a computed path (`ComputedFiles`).

## What the code does now

`Redefined` takes a block that `instance_exec` is passed, and an `extend` on an object that the text does not name, for a definition of any name on any class. Every type from the code of methods is `untyped` then.

## Size

Measured on main 35c1a999d, with scarp, on a public gem of 6,701 places whose own signatures were taken away. It loads a settings file of its user, runs blocks that its user registers, and extends an object with modules that its user names.

| What is taken away | Class or value | Interface |
| --- | --- | --- |
| nothing | 0 | 0 |
| the two lines with `load` | 0 | 0 |
| the guards for all code from outside (`load`, blocks, modules) | 0 | 0 |
| the guards for the gem's own calls by a computed name | 0 | 0 |
| the guards for the code from outside, with the gem's six calls by a computed name written out in a copy, and its own three `extend`s of a named module read as known | 598 | 942 |

So `load` was the reason that was printed, and one of three that each hold every type alone. `load` now stands on the premise, and the names of the gem's `send` from a literal table (`actual.send({ "at-least" => :>= }[compare], expected)`) are read (`TableSends`). The blocks and the modules from outside are left.

Settings that only call the gem, or define names of their own, broke no type in the cases tried. A subclass that overrides a method, a class opened again, and a variable written with `instance_eval` did. The same files break the same types on main where the gem has no `load`.

## What would settle it

The rule of the next section, built and measured, and a decision whether the premise covers what is left of a gem's public methods.

## What a block or a module that a user gives would need

`target.instance_exec(&block)` and `object.extend(given)` run what a caller passes.
Some callers may stand in the project's own texts, tests included, and those get no premise. So a rule comes first, and the sentence covers only what is left.

1. The method that takes the block or the module is followed to its callers in every text, as `GivenNames` follows a name. Where a way to call it is not settled, the guard stays as it is.
2. A block that a caller writes out is read as code that runs on the receiver of `instance_exec`: its defs, its writes of instance variables, and its calls of a definer count there. A module that a caller names counts as mixed into that object.
3. A value that the project hands on from a place that the texts do not show (a variable read from a file, the result of a call by a computed name) keeps the guard.
4. What a user of the gem passes to a public method is code from outside, and the sentence above covers it. Nothing in the texts can show it.

In a Rails application every caller stands in the texts or in a library, so 1 to 3 could settle a block there with no premise. In a gem, a public method that takes a block always needs 4.
None of this is built or measured.

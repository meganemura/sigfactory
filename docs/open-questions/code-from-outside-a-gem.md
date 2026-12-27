# May a type stand on code from outside the project that no text shows?

## What is unsure

A gem's own text does not hold the code of the people who use it. That code may reopen a class of the gem, or inherit from one and override a method with another type:

```ruby
class Step
  def title = "plain"
  def label = title       # String, unless a user's class overrides title
end

def self.read(path) = load(path)      # a settings file of the user
```

sigfactory takes for granted today that no such code changes a type, but it does so in three different ways.

- With no line that runs outside code, `label` is `::String`. A user can still reopen `Step`.
- With `require(path)`, it is `::String` too. `ClosedWorld::METHOD_PREMISE` says so in a comment, and `sigfactory assumed` does not print it.
- With `load(path)`, `instance_exec(&block)` of a block that the user gives, or `extend` of a module that the user gives, every method of the project is `untyped`.

The outside file can do the same harm in each case. The line that is visible in the text does not make it more likely.

This is another matter than a project that defines methods by names it computes (`define_method(name)`). There the text shows the code that may replace a method, and the guard has to stay.

## What the code does now

`Redefined.runners` takes a `load` of a path that the text does not settle for a definition of any name on any class. `Redefined` does the same for a block that `instance_exec` is passed, and for `extend` on an object that the text does not name.

## Size

Measured on main 35c1a999d, with scarp, on a public gem of 6,701 places whose own signatures were taken away. It loads a settings file of its user, runs blocks that its user registers, and extends an object with modules that its user names.

| What is taken away | Class or value | Interface |
| --- | --- | --- |
| nothing | 0 | 0 |
| the two lines with `load` | 0 | 0 |
| the guards for all code from outside (`load`, blocks, modules) | 0 | 0 |
| the guards for the gem's own calls by a computed name | 0 | 0 |
| the guards for the code from outside, with the gem's six calls by a computed name written out in a copy, and its own three `extend`s of a named module read as known | 598 | 942 |

So `load` is the reason that is printed, and one of three that each hold every type alone. The other two are the blocks from outside and the gem's own `send` of a name from a literal table (`actual.send({ "at-least" => :>= }[compare], expected)`), whose names the text does give.

The invented shop writes the same signatures with and without the guard on `load`. No other application was measured.

Settings that only call the gem, or define names of their own, broke no type in the cases tried. A subclass that overrides a method, a class opened again, and a variable written with `instance_eval` did. The same files break the same types on main where the gem has no `load`.

## What would settle it

A decision of the owner on one sentence, such as "code from outside the project replaces or overrides no method of the project with one that gives another type, and writes no other type into its variables".
If it is taken, `sigfactory assumed` prints it with the number of types that stand on it, `Sigfactory.does_not_hold` withdraws it, and `load` is read as `require` is.
A block or a module from outside needs more than the sentence, as the next section says.

## What a block or a module that a user gives would need

`target.instance_exec(&block)` and `object.extend(given)` run what a caller passes.
Some callers may stand in the project's own texts, tests included, and those get no premise. So a rule comes first, and the sentence covers only what is left.

1. The method that takes the block or the module is followed to its callers in every text, as `GivenNames` follows a name. Where a way to call it is not settled, the guard stays as it is.
2. A block that a caller writes out is read as code that runs on the receiver of `instance_exec`: its defs, its writes of instance variables, and its calls of a definer count there. A module that a caller names counts as mixed into that object.
3. A value that the project hands on from a place that the texts do not show (a variable read from a file, the result of a call by a computed name) keeps the guard.
4. What a user of the gem passes to a public method is code from outside, and the sentence above covers it. Nothing in the texts can show it.

In a Rails application every caller stands in the texts or in a library, so 1 to 3 could settle a block there with no premise. In a gem, a public method that takes a block always needs 4.
None of this is built or measured.

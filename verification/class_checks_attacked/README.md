# Checks of a class at the head of a method, attacked

`raise TypeError unless Customer === row` at the head of a method lets sigfactory write `::Customer row`.
The type is a demand on the callers. It is wrong where the method takes another value and ends without an error.

    bundle exec ruby -W0 run.rb CHECKOUT forms/constants.rb

boots one copy of the shop with the forms of a file, calls the methods with Ruby, and prints each written parameter beside what Ruby took.
`ASK!` marks a method that took a value and has a type: read the row, since the value may be of that type (`Holder#opt` takes nil, `GateC#take11` its own class, `Gated#take10` and the rows of `ChildDoor` are right too).

- `in_one_method.rb`: 32 ways to write the check in one body.
- `callers.rb`: checks of 25 wide classes and modules, with 50 callers that Ruby takes, for `sigfactory check`; and bodies that go on after a check.
- `constants.rb`: which class the name in the check is, with constants that only a late file sets.
- `other_defs.rb`: instance variables, a def handed on to, classes below, defs written twice.
- `retried.rb`: a `retry` after another value was given, transactions, and variables written between the check and the read.
- `blank.rb`: a class under `BasicObject`, whose `raise` is a missing method.
- `again.rb`: more ways to give the constant, the value, or the raise, tried on the repairs.
- `current.rb`: checks ahead of `super` in the writers of `Current`.

## Found at 14ef9073c

- A constant of the name nearer to the check, which only a late file makes: `K = Struct.new(:x)`, `Class.new`, `Data.define`, a regular expression, a lambda, or a string in the class, and a module with a class of the name that a late file includes. Eight forms get the class at the top.
- `rescue TypeError; row = Customer.first!; retry`: the method takes a 1, and the parameter gets `::Customer`. An interface has the same fault (`rescue NoMethodError`) without this rule.
- `raise` in a class under `BasicObject` with a `method_missing` that returns.
- `sigfactory assumed` counts a parameter only where the check names it: not one that asks through another local or in a method it is handed on to.

No caller that Ruby takes was refused.

At 0cf4ddfdf all of these are closed, and `again.rb` and `current.rb` found nothing more.
The suite found one fault that no form here has: the facts call `eql?` on the classes of the app, so a class with an `eql?` of its own that takes other arguments stops them.

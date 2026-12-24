# What a helper gets from the view it runs on

The rule: a call that a helper module makes on itself, and a delegate to such a view, has the union of what every method gives that may answer on an object with the module: another helper, a method that `helper_method` writes, one of Rails, or a named route.

`shop_cases.rb` holds 40 forms for `bin/probe`, one booted shop each (`ONLY`). `AskHelper` calls a name that `WordsHelper` answers with a String, and in each form some other object has `AskHelper` and answers the name with 1. What the rule missed:

- A test that includes `ActionView::TestCase::Behavior`: it gets the helper of its name, as a test below `ActionView::TestCase` does.
- `let(:name)` in a spec of the helper. `def` in the same place was seen.
- A template: `<% def name = 1 %>` puts the method on the class of the views, and `<% extend AskHelper %>` gives the module to a view that no controller's helpers say.
- An object that answers the name in `method_missing`: a class of its own with one, `delegate_missing_to`, an `OpenStruct`, and a helper beside it. Only the delegate was wrong there, as the checker gives the helper's own call no type.

Conditions for the rule:

1. A holder is any class, group of specs, or template that gets the module, by whatever statement, or the rule leaves the name untyped.
2. The names that a holder answers are those of its defs, and of each macro that makes one: `let`, `let!`, `subject`, `attribute`, and the like.
3. A holder that has a `method_missing`, its own or one from above or beside it, answers every name that it does not define.

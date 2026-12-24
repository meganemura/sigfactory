# A variable named by the class of the object

The rule: `instance_variable_set "@#{instance_name}", value`, where the text makes the name from `self.class.to_s` by calls that the literals settle, writes the variable that the booted app gives for each class that has the module, and no other.

`shop_cases.rb` holds 36 forms for `bin/probe`, one booted shop each beside a right one (`ONLY`). `run_forms.rb` shows what Ruby gives for each. These gave a wrong type:

- Two writes of one module with the same calls, one of them through a method that a class of the app has too, or a class below it. The fact of the write that stands is found by the module and the calls alone, so it answers for the other one.
- `clone` with no receiver in the class, and `dup` on a variable that holds the class: the copy takes the name of the constant it is put in.
- `ActiveSupport::Inflector.inflections` in a method: a later rule changes `pluralize` and the like.
- A script's class below one that is written by another constant (`Base = Card`, `class NoteCard < Base`). In an app with any `prepend`, another rule takes the type away.
- A copy of the module (`Twin = Marks.clone`), included in another class. This is wrong for a module whose write has no computed name too, and without the rule.

Conditions for the rule:

1. A fact answers for a write only by the write's own def and the methods it goes through, not by its wording.
2. A `clone` or a `dup` that may be of the class closes the rule, by whatever receiver: no receiver, self, or a value whose class the checker does not know to be another.
3. A text that states a rule of the inflections outside what the boot ran closes the calls that read them. What an initializer states under a condition on the environment is the same question; it was not run.
4. A superclass that the app does not hold under the name the text writes is no known class: it closes the rule as a computed one does.
5. A module that is made as a copy of another has its methods, so it counts as that module.

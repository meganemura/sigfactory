# Holds by receiver, and a load by a settled path

A type of a call is held back where another body may answer it.
Three rules let the type stand where that body cannot be the one that runs:
the receiver is of a class the other body does not belong to (S, P), nobody reads the value of the call (D),
or a `load` names a file by a path the text settles (L).

## Conditions

1. **S.** A struct that no constant names answers only for a value that may be such a struct. A value of class `Box` may not be one, unless the text leaves the superclass of `Box` or of a class above it open. `class Row < ROWS[0]` leaves it open, and so does a class below `Row`.
2. **S.** A value of type `Class` or `Module` may be any class, so any `def self.name` of the project may answer `name` on it. `self.class` in a method of a module gives such a value.
3. **P.** A module put ahead of a class's own methods with `Box.singleton_class.prepend(Mark)` answers the names of `Mark`, of what `Mark` holds, and of what it gets later.
4. **D.** The other body may change what a later line reads: a list, a variable of an object, a local that a kept block writes, or a parameter of the body itself. Each of these needs its own reason to keep its type.
5. **L.** `load path, Mark` gives the defs at the top of the file to `Mark`, not to `Object`. The path alone does not say what the file changes.
6. **L.** `Rails.root` is the root of the application's configuration, read at each call. A path stands only where no text gives the configuration, `File`, `Pathname`, or `__dir__` another body.

## Files

- `cases.rb`: 59 forms of S, P and D with four controls.
- `superclass_cases.rb`: a class whose superclass the text does not name, and a value of type `Class`.
- `dropped_cases.rb`: 19 forms of D, each beside a control in which no other body answers.
- `load_forms.rb`: asks the rule that reads `load` about 32 texts. A `MISS` is a load of another file, or into another module, that the rule takes for a plain load of `script/x.rb`.
- `load_shop_cases.rb`: five forms in a booted shop, one at a time by `ONLY`.

Run a case file with `bundle exec bin/probe --checker steep FILE`. A `HOLE` is a type that does not hold the value.
In `dropped_cases.rb` no list keeps its type even in the control, so those rows say nothing of the rule for dropped calls.

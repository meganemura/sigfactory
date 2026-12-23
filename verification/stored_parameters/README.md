# Forms against parameters kept in a variable

Each form is a class of its own in a booted copy of the shop. `run.rb` runs `sigfactory rbs` on it with `SIGFACTORY_INTERFACES=1`, `SIGFACTORY_HANDED_ON=1`, and `SIGFACTORY_STORED_PARAMETERS=1`, reads what it says of the parameter `x`, and then runs the form with a value that answers `name` and with one that answers nothing.
`WRONG` says that the second run ended where the type asks for `name`, or asked for a method where the type says that any value will do.

    SIGFACTORY=<checkout> SHOP=<a copy of the shop with its database> ruby run.rb forms.rb /tmp/sf/a '^A (control|alias runs)'

One form can take the type from the others, so a risky one runs in an app of its own beside the controls. `jobs.txt` has the groups: file, name, pattern. A group whose controls print `none` tests nothing.

At commit 7acf0a8b40929847c49646f4328d2da46e470661, with scarp and Ruby 3.4.10, 21 forms are wrong:

- The method runs again inside itself, and the variable then holds the other value: through `alias`, `alias_method`, `define_method`, `method_missing`, `to_s` of an interpolation, `to_a` of a splat, `===` of a `when`, a lambda in a constant, and a method that a string defines.
- The reader is replaced in a class below, or by a `def` on one object.
- Something else reads the variable: a `def` in `Class.new(Box) { }` (by the variable and by the reader), in `Box.class_eval { }` of a method, of an initializer, and in a file that opens the class outside the check, a module that another class includes into it, a `def` on one object, a string of code, and `def_delegators` with the variable's name in a constant.
- A class below makes the only method that asks private.

`B the reader outside` prints `WRONG` too. The rule says that what a caller does with the value of a public reader is the caller's, so it is not counted.

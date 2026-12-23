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

At commit 2d6fb75745c8211b9cac2e0adaa6b29cac87a6c9 all of these are right. `forms_library.rb` then has 16 wrong forms of one cause: the method runs again inside itself through a def that a library or Ruby calls, and the def that starts it is spelled in another form than its name.

- a setter behind a key: `assign_attributes(done: true)`, `self.attributes = {...}`, `Row.new(note: 1)` run `done=` and `note=`
- a def that a class method of a library runs on an instance: `Job.perform_now`, `Mail.done`, `CurrentAttributes`, and the `initialize` behind `new`
- a def with a name that Active Model or Active Support calls: `validate_each`, `validate`, `attributes`, `as_json`, a subscriber's def
- `send(@how)` in `to_s`, where a caller elsewhere gives the name
- a constant that holds an object and has the last name of a class

`forms_way.rb` with `jobs_way.txt`: another writer of the variable runs between the write and the read (a def of the class, an attribute writer, a library, a conversion, a target of `for`, `rescue`, or a multiple assignment), and ways a stale value travels on. At commit be002da882e0a0881b54591b67fb89efc1506072 both controls have a type in every job and no form is wrong.

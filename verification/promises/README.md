# Types written as promises

A person or an agent writes `(::User) -> void` for `def notify(user)`.
Nobody derived that type. It is a promise: nothing but a User arrives there.
[Promises.lean](Promises.lean) says when such a promise is true.
It lists, from the text alone, the places where a promise can break, and proves that the list is complete for every run of its model.

## What is proved

- `first_break_is_listed`: in every run, the first event that breaks a promise is at a place of the list. A run that raises, or that never ends, counts too.
- `holds_under_the_list`: a run that keeps the promises at the listed places keeps them everywhere. The list is then a finite set of premises, each with a name and a place, and closing a leak takes one away.
- `closed_is_true`: with an empty list, every promise is true in every run.
- `a_line_stands_on_its_part`: to trust one line, take any part of the lines that holds it. The list for that part alone is enough, so a place outside it is no premise of the line. Two parts can give two lists for one line, and either will do (`two_ways_to_trust_a_line`).
- `a_check_closes_the_call`: a check around the argument, as `raise unless User === user`, takes the call off the list. It puts nothing on the list where Ruby's own method answers the check. The next sections say when that is so.

## What is a leak

| Place | When it is on the list |
| --- | --- |
| A call that may run the method | Its argument has no type or one that does not fit. The name may be computed (`send`), and code that nobody read counts as a call of every promised method |
| The end of a method | The type of the body is unknown, or does not fit the promised result |
| A value with a signature of a library | The signature is taken, and nothing here shows that it is true |
| A check | An object that is asked may have an `is_a?` or a `===` of its own, which can say yes of any value |
| Code that nobody read | It may define or replace methods |

For each of these, the file has a program and a run that breaks a promise there first (`needs_...`). So a list without one of them would be wrong.

## A line with no leak of its own is not yet true

~~~ruby
def notify(user) = log(user)   # promised: a User
def log(user) = nil            # promised: a User
notify(JSON.parse(text))
~~~

No place names `log`: its one call hands on what `notify` promised.
A Guest arrives there all the same, because `notify` leaks (`its_own_places_are_not_enough`).
Count the leaks of a line together with those of every line that its places take a type from.
Lines may lean on each other in a circle. That is sound where the whole circle has no leak (`a_circle_closes`).

## Which check closes a leak

`is_a?` is a method, and the value answers it.
A Guest with `def is_a?(type) = true` passes `raise unless user.is_a?(User)` and arrives (`needs_question`).
The forms rest on different things:

| Check | What must be true for it to close the leak |
| --- | --- |
| `user.is_a?(User)`, `kind_of?`, `instance_of?`, `user.class == User` | No object that may come here answers that name in its own way. Where the value has no type, that is every class of the process (`asking_the_value`), one that answers in `method_missing` included |
| `User === user`, `case user when User`, `user in User` | `User` answers `===` with Ruby's own `Module#===`. That is one object and not every class (`asking_the_class`) |
| `Module.instance_method(:===).bind_call(User, user)` | Ruby's method was there when this line took it, and `bind_call` is Ruby's own. A `===` of `User` does nothing to it |

So `User === user` is the check to write, and its premise can be asked of one class:

~~~ruby
ruby = Module.instance_method(:===)
Kernel.instance_method(:method).bind_call(User, :===).unbind == ruby && ruby.source_location.nil?
~~~

`Kernel`'s own `method` is asked, since a class can have a `method` of its own.
The answer is false for a `===` on the class, on a class above it, or in a module that `User` extends.
It says what the process holds now. A `def`, an `alias`, or a stub of `===` that runs later, and a refinement of it in the file, have to be found in the texts. A refinement changes `case` and `in` too.
So does another value of the constant: `User === user` asks what `User` holds when the line runs, and after `remove_const` and `User = Guest`, or a stub of the constant, a Guest passes while the class that was asked before still answers as Ruby does.

In real libraries both occur. This is what Active Support 8.1.4.1 gave on Ruby 3.4.10:

| | `is_a?` | `===` |
| --- | --- | --- |
| `5.minutes` for Integer | true | false |
| A time with a zone for Time | true | true, since Active Support gives Time a `===` of its own |
| A `DeprecatedObjectProxy` around a User for User | true | false |

A model of Active Record 8.1.4.1 answers `===` with Ruby's own method.

Three more things have to hold for any of these:

- `raise` is Kernel's own on the object that runs the check. With a `raise` that returns, every value goes on.
- The value that was checked is the one that is read later (see `eval` and the like below).
- `|| user.nil?` asks the value again, and an object with `def nil? = true` passes. `NilClass === user` asks the class.

A check at the head of a method closes no call. The Guest arrives, and then the method raises. It gives a type to the reads below it, in that one def: a method of a class below has a body of its own.

## What is assumed

The proof does not assume that the list is complete: the runs are defined with neither the promises nor the list. It does stand on this:

- **The translation.** That a Ruby text is the `Program` of the model is trusted, and so is the table of which class answers which name with which method. No translator writes this form today, and nothing in `lib/` reads this file.
- **The types.** `typeOf` is a small checker of the model and not Steep or scarp. A type that those give, and that this one would not, is a premise.
- **What the model leaves out.** A method has one parameter, and a local is written once. An instance variable is a value with no type, so its reads put a call on the list where a promise on the variable could take it off. There are no blocks. A value is known by its class alone.

A translator has to keep to these forms, since the proof cannot see where it does not:

| Ruby | In the model |
| --- | --- |
| Code that nobody read, and a library method that may call back | `unread`. A plain call does nothing to the program only where no row of the table answers it |
| A second name for a method, as with `alias` | A row for each name, with the same def (`another_name_is_listed`) |
| A name that the class lacks, where it has a `method_missing` | A row for the name with the def of `method_missing`, whose own calls are then listed (`another_name_is_listed`) |
| `public_send(:notify, x)`, `method(:notify).call(x)`, `instance_method(:notify).bind_call(desk, x)` | A call of `notify` by name, or by any name where the text does not show it. For `bind_call`, a name of its own that gives that very def, as for `super`. A method object that goes elsewhere is an `unread` at the place that takes it |
| `define_method`, `class_eval`, `prepend`, a `def` that runs later, in code that was read | A row for each def that may ever answer the name, beside the first, from the start. Each such def has the line of the name, so its result can leak. Where the name or the class is not shown, `unread` |
| `include`, `extend`, or `prepend` of a module, also one that runs later or on one object | A row in `above` for each class whose object may ever get the module, from the start, and rows in `answers` for the methods it brings. `Guest.new.extend(Loud)` puts Loud above Guest. Where the object or the module is not shown, `unread` |
| A def on one object: `def guest.quiet`, `define_singleton_method` | A row for the class of the object, beside the def that the class has |
| `return value if test` | A `branch`: the value in one arm, all that follows in the other, so both are ends of the def. A def with a `return` that has no such form, as one in a loop or in an argument, runs as `unread` |
| A check | `check` with the object that is asked. The table then needs each `is_a?` and `===` that any class has, those of the libraries too. A `===` that asks the value again, as `other.is_a?(self)` does, is a check that asks the value |
| `raise` on an object that has a `raise` of its own | A plain call, so what follows still runs |
| A method in the table with no text, as one written in C | Nothing to do: it runs as `unread` |
| A def where a local can change out of sight: code that gets its Binding (`eval`, `binding.local_variable_set`), a write in a `rescue` or an `ensure`, a loop, a second write | Each read of the local is an `outer` value with no type. `unread` does not write a local |
| `User.new(x)` | The object, a call of `initialize` with x, then the object, where `new` is Ruby's own for that class. Else a call of the `new` that the class has |
| An argument that the call leaves out | The default as the argument of that call, or an `outer` value with no type where it reads the object |
| `super` | A call by a name of its own, which the table gives to the method above |

Next come promises on instance variables, whose writes are leaks of the first kind.

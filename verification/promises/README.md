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
- `a_check_closes_the_call`: `raise unless user.is_a?(User)` on the argument takes the call off the list.

## What is a leak

| Place | When it is on the list |
| --- | --- |
| A call that may run the method | Its argument has no type or one that does not fit. The name may be computed (`send`), and code that nobody read counts as a call of every promised method |
| The end of a method | The type of the body is unknown, or does not fit the promised result |
| A value with a signature of a library | The signature is taken, and nothing here shows that it is true |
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

## What is assumed

The proof does not assume that the list is complete: the runs are defined with neither the promises nor the list. It does stand on this:

- **The translation.** That a Ruby text is the `Program` of the model is trusted, and so is the table of which class answers which name with which method. No translator writes this form today, and nothing in `lib/` reads this file.
- **The types.** `typeOf` is a small checker of the model and not Steep or scarp. A type that those give, and that this one would not, is a premise.
- **What the model leaves out.** A method has one parameter, and a local is written once. An instance variable is a value with no type, so its reads put a call on the list where a promise on the variable could take it off. There are no blocks. A value is known by its class alone.

A translator has to keep to these forms, since the proof cannot see where it does not:

| Ruby | In the model |
| --- | --- |
| Code that nobody read, and a library method that may call back | `unread`. A plain call of a method that is not of the program does nothing to it |
| A method in the table with no text, as one written in C | Nothing to do: it runs as `unread` |
| A def where a local can change out of sight: `eval` with its binding, a write in a `rescue` or an `ensure`, a loop, a second write | Each read of the local is an `outer` value with no type. `unread` does not write a local |
| `User.new(x)` | The object, a call of `initialize` with x, then the object |
| An argument that the call leaves out | The default as the argument of that call, or an `outer` value with no type where it reads the object |
| `super` | A call by a name of its own, which the table gives to the method above |

Next come promises on instance variables, whose writes are leaks of the first kind.

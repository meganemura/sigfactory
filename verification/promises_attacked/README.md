# Types written as promises, attacked

Questions to `verification/promises/Promises.lean` at commit 8b7d7750a, on Lean 4.36.0 and Ruby 3.4.10. The file compiles with no `sorry`, and its theorems say what their comments say about the model. `Attack.lean` and `locals.rb` ask what the model leaves out.

- **The premise can be met.** `ordered` and an empty list hold for the circle of the file, and `closed_is_true` speaks of a run in which both methods are entered (`admin_is_fine`).
- **A def with no body stops the runs.** Where the table of answers names a def that has no body, a call of it can only be cut (`stuck`). Its promised result is taken with nothing on the list (`nothing_listed`), and what comes after the call is in no run.
- **Nothing writes a local.** `unread` leaves the locals as they were, and its comment names `eval`. In Ruby `eval("user = 1")` changes the local, and a `rescue` leaves one nil. No expression of the model says either, so such code cannot become `unread` (`locals.rb`).
- **`made` has no argument.** `User.new(value)` hands a value to `initialize`.

`lean -o Promises.olean Promises.lean`, then `LEAN_PATH=. lean Attack.lean`, in a folder that holds both. `ruby locals.rb` prints what arrives.

Asked again of d3a752caf: a def with no body runs as unread code and its result is listed, so `nothing_listed` and `stuck` no longer hold and `Attack.lean` stops at them, as it should. The file says what `eval`, `rescue`, and `new` have to become.

## Checks, asked of 5c2a40c34

The runs of a check are wide enough: the method that answers may be given any object, do anything its body does, change the table, and say yes or no. The figures of the README for Active Support are the same here. `checks.rb` and `Extended.lean` hold what its table of Ruby forms lets through:

- **An object that takes a module while the program runs.** `ring(Guest.new.extend(Loud))` passes `Loud === value`, and `value.show(1)` runs `Guest#show`. With the classes as their texts write them the list is empty (`nothing_listed`). It needs a row in `above` (`listed`). A method that is written on one object (`def guest.quiet`) is not named either.
- **A constant that is given another class.** `User === value` asks what `User` holds then, and the question of the README answers yes for the new class.
- **`return`.** The value that leaves a method early is not the end of its body.

## Variables, asked of cf1378c1e

The runs hold each way that a variable gets, keeps, or loses a value in the forms of the model, and I found no event that is too weak. What `after` and `finished` take as written is proved and not assumed. `Variables.lean` and `variables.rb` hold what the table of Ruby forms does not say:

- **Who calls from outside.** `ready`, `whole`, and `takes` are asked at each call in the program. A method that only a library calls (an action, a handler of `rescue_from`, a job) has no such place, and a false `ready` line takes the read off the list (`no_call_no_leak`).
- **`new` on a class that is not named.** `def self.build(value) = new(value)` and `page.class.new(value)` make an object of a class below. Read as `Page.new`, the `initialize` of that class is not asked (`below_is_not_asked`, `each_class`).
- **`remove_instance_variable` in code that was read**, `initialize_dup` and `initialize_clone`, and an `ensure` that returns, which ends the raise.

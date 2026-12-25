# Types written as promises, attacked

Questions to `verification/promises/Promises.lean` at commit 8b7d7750a, on Lean 4.36.0 and Ruby 3.4.10. The file compiles with no `sorry`, and its theorems say what their comments say about the model. `Attack.lean` and `locals.rb` ask what the model leaves out.

- **The premise can be met.** `ordered` and an empty list hold for the circle of the file, and `closed_is_true` speaks of a run in which both methods are entered (`admin_is_fine`).
- **A def with no body stops the runs.** Where the table of answers names a def that has no body, a call of it can only be cut (`stuck`). Its promised result is taken with nothing on the list (`nothing_listed`), and what comes after the call is in no run.
- **Nothing writes a local.** `unread` leaves the locals as they were, and its comment names `eval`. In Ruby `eval("user = 1")` changes the local, and a `rescue` leaves one nil. No expression of the model says either, so such code cannot become `unread` (`locals.rb`).
- **`made` has no argument.** `User.new(value)` hands a value to `initialize`.

`lean -o Promises.olean Promises.lean`, then `LEAN_PATH=. lean Attack.lean`, in a folder that holds both. `ruby locals.rb` prints what arrives.

Asked again of d3a752caf: a def with no body runs as unread code and its result is listed, so `nothing_listed` and `stuck` no longer hold and `Attack.lean` stops at them, as it should. The file says what `eval`, `rescue`, and `new` have to become.

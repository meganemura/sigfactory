# One premise on the values a library holds

`Rails.application`, `Time.zone`, a controller's `request`, and a record's `errors` give a value that a library keeps in a variable.
The type of each holds until code puts another value there.
sigfactory reads the checked code for a replacement and takes the type away where it finds one.
Reviews kept finding forms that no reading sees: a name that comes from a variable, a string that is run, a class reached without its constant.
Taking every type away wherever such a form stands would have cost Lobsters 286 typed calls for `request`, `response`, `message`, and `config`, 151 for `Rails.application`, and 21 for `Time`, for code that replaces none of them.

**Decision.** These types stay, under one premise with a name, `library values`:

> no code replaces a value that a library holds in a way that hides the name of what it writes, such as a method name, a variable name, or a string of code that is put together at run time or handed on to the file that writes it, or a class reached without its constant

- It covers a value that a library holds, and nothing of the app's own. A type of the app's own class, constant, or variable still has to show every write.
- It covers a hidden name alone. A replacement that spells the name and still leaves the type in place is a defect of the check, as before.
- It is the only one of its kind that is on by default.

## How to follow it

- `Sigfactory::Contracts::LIBRARY_VALUES` is the one text. No contract writes it. The builder of the shipped files adds it to each contract that reads a library's variable, keeps its guard's value in one, or reads through a method that does, so a new contract cannot leave it out. Four contracts had each named a part of it in their own words, and those words are gone.
- `test/contracts_test.rb` holds the list of the 24 contracts that rest on it. A change of the list shows in the diff.
- In an app, `sigfactory assumed | grep "library values"` prints the types that rest on it. With `Sigfactory.does_not_hold` and the sentence in `config/sigfactory.rb`, every one of them is untyped.
- With `SIGFACTORY_LEDGER=1`, each type taken from a method body names the sentence among the hypotheses it stands on. The ledger had looked a method of a class's own object up under the name a contract gives it (`Time::<<self#zone`), and the checker calls it `Time.zone`, so those rows named no contract. A method made for a value of the app, such as `current_user`, and the reader of a guard were lost the same way. The ledger now asks the writer of the signatures, which knows the names it wrote.

## What it is worth

Calls whose result has a type, with the premise and without it, on the same code:

| | types from bodies off | on |
|---|---|---|
| Lobsters | 7,071 to 6,641 (430) | 7,184 to 6,753 (431) |
| Campfire | 3,294 to 3,184 (110) | 3,334 to 3,224 (110) |
| CodeTriage | 1,320 to 1,282 (38) | 1,403 to 1,365 (38) |
| Writebook | 2,251 to 2,251 (0) | 2,322 to 2,322 (0) |

Writebook got none of these types then: one `instance_variable_set` with a name from a variable took them away there.
[Which computed names take a library's type away](22-names-in-sight.md) gave them back.

Of the types taken from method bodies, 35 of 384 method results of Lobsters go without the premise, and 5 of 92 and 2 of 41 instance variables of CodeTriage. Campfire loses none.

The reads that lose their type with types from bodies off, by method. The rest of the calls above are calls on what these give, such as `flash[:notice] = text`.

| | Lobsters | Campfire | CodeTriage |
|---|---|---|---|
| `Rails.application`, `Rails.configuration` | 122 | 17 | 0 |
| `flash`, `session` | 163 | 2 | 12 |
| `errors` | 70 | 17 | 1 |
| `request`, `response`, `headers` | 37 | 69 | 14 |
| `Time.current`, `Time.zone` | 41 | 0 | 2 |
| a mailer's `mail`, `deliver_now` | 25 | 0 | 1 |
| Devise's `current_user` | 0 | 0 | 33 |

## Which of these could do without it

The premise covers two bodies of code, the app's and that of its gems, and they differ.

**The app's code holds few hidden names.** Read with Prism over the Ruby files of `app/`, `lib/`, and `config/`, the calls of `send`, `public_send`, `instance_variable_set`, and `class_eval` whose name or text is no literal are 7 in Lobsters, 1 in Campfire, 0 in CodeTriage, and 8 in Writebook.
A writer takes an argument, and the 7 calls of Lobsters and the 6 `send` calls of Writebook pass none beyond the name, so none of them calls a writer.
A rule that counts arguments would then leave the Ruby files of CodeTriage and Lobsters with none of these forms, for all 24 contracts.
Code that reaches a class without its constant, as `const_get` and `constantize` do, still has to be counted the same way.
Left are Campfire's `public_send(direction, size)` on a relation, whose receiver the checker types, and in Writebook one `instance_variable_set` in a controller and one evaluated text.

**The code of the gems is not read.** For the gem that owns a variable, the builder reads every mention of it. For the other gems of an app nothing does.
To drop the premise there, the booted app would have to list the hidden names in the gems it loads, and a rule would have to show for each that it reaches no such value.

So the types that no public method of the library writes come first: `errors`, `inbound_email`, Devise's `current_user`, and the `headers` of a response.
For those a rule has to answer only the names given to `instance_variable_set`, the evaluated texts, and a new definition of the reader.
`Rails.application`, `Time.zone`, `request`, `response`, `flash`, `session`, and a mailer's `message` have public writers, so they need every computed `send` as well.

The first step is the app's side: say per app that its own code has no hidden write, and let the premise speak of the gems alone.

# Constants written with a literal

`MAX_EDIT_MINS = 90` says its type, and sigfactory wrote it untyped, since the value comes from running the app's code.
With `SIGFACTORY_LITERAL_CONSTANTS=1` the constant is `::Integer`.
The switch is off by default, because one premise is left that neither the texts nor the booted app show.

Later: the switch is gone since December 23, and the types are on. A library's value under a hidden name is a premise that sigfactory states and a project can withdraw. Three lines that took every constant of two apps away are now read for what they can do: a send whose names the callers write, a string macro, and a script that never runs with the app.

## Which value a read finds

A read of `PI` in `Math::Probe` gives `Math::PI`, a Float, until `Math::Probe` assigns its own `PI = 90`.
A constant in a module around the reader, in a parent class, or from `const_missing` answers in the same way, before the assignment or after a removal.
The first rule asked which owner answers and lost to each of these.

The rule now asks about the last part of the name alone.
Every write of the name in any Ruby file of the app, tests and scripts included, must give one type.
Then it does not matter which owner a read finds, or when.
Three things can still answer, and each takes types away:

- A library that holds the name. Reflect asks every module of the booted process, private constants and autoloads that have not run included. On four apps this costs 19 of 191 names.
- A class that answers `const_missing` itself.
- Code that writes a constant it does not name, which the next section is about.

A list or a hash is `::Array[untyped]` or `::Hash[untyped, untyped]`.
Its elements would be known, but a copy of a frozen list can grow, and the checker keeps the element type of the copy (`KINDS.dup << "total"`).
Another `freeze`, `+`, `-`, or `*` in the app's texts, on any class or in a refinement, takes the types that stand on it away.
So does a `using`, since a refinement of a library does not show on the class.

## Which code writes a constant without naming it

The first rule listed the calls that take a name, and followed a parameter to the callers that the texts show.
Both failed.
Each review found one more call that takes a name, such as `Symbol#to_proc`, `enum_for`, or `def_delegator`.
And a method has callers that no text shows: Ruby calls `method_added`, and Active Job calls `perform`.

The rule now looks for the names themselves, wherever they stand.

- The constant's name as a string or a symbol, or before an assignment inside a string, takes the type of that name away. A call that only reads, as `const_get` does, is left out.
- A method that writes a constant or runs a string (`const_set`, `class_eval`, and the like), spelled as a string or a symbol or defined again, takes every type away. The literal form `send(:const_set, :NAME, value)` counts as the write it is.
- A computed name takes every type away wherever a call takes the name of a method, and so does an eval of code that is no literal. Nobody asks which values the name can have.
- A string is searched for the same as code, wherever it stands, since a library may run it. `delegate :a, to: "Shop.const_set(:LIMIT, 1)"` does, and so do `trap` and `def_delegator`.
- A template, or a file that Ruby refuses, is searched by its text too. A `load` in a template takes every type away, whatever its path.

The list of the calls that run a string was refused for the same reason as the list of the calls that take a name. Seven such calls were found in one review, and the eighth spelled neither the constant nor a writer. A search of the string finds the computed call in it.

## Which files count

Every Ruby file of the app is read, checked or not: tests, Rake tasks, scripts with no ending, and files in folders that a link leads to.
Files of other kinds count too, since `load` runs a file of any name, and so do a method object of `load`, `import` in a Rakefile, and `eval_gemfile`.
So the content decides, and not the name: a file that Prism takes without an error is read as Ruby, a `.txt` file too.
That costs no constant on the four apps, and 0.2 to 1 second for the reading of all files.

A text that is not read exactly takes every type away.
Those are a text with bytes that are no UTF-8 outside a comment, and one whose first lines name another encoding.
In Shift_JIS a character may end in the byte of a backslash, and a reader of UTF-8 then takes the code after it for the inside of a string.

A `load` takes every type away unless its path is settled and is one of the texts read.
A path is settled when it starts at `Rails.root`, `__dir__`, or `__FILE__` and the rest is written out, in a local too.
`load "config/limits.rb"` is not settled, because Ruby looks for it on its load path and then in the folder the process runs in.
An earlier form compared the end of the path. An unrelated `lib/config/limits.rb` then stood for a `config/limits.rb` that no one had read.

`Dir.glob("#{Rails.root}/app/overrides/**/*_override.rb").each { load _1 }`, which the Rails guide shows, takes nothing away: each file it can give is one of the texts.
That holds for a folder of the app that contains no skipped folder (`node_modules`, `sig`, `vendor/bundle`, `vendor/cache`), and only where no link leads to a file of the app.

## What is taken for granted

- No library holds, writes, or removes the name at another time than the booted app showed. The facts are one look at the app after the boot.
- The app hands no library a value that its Ruby texts and templates do not spell and that the library then uses as the name of a constant, as the name of a method, or as code. Such a value is put together (`%w[const set].join("_")`), read from the program (`Shop.constants.first`), or read from outside (a request, a file, the environment).
- A computed `require` loads one of the app's texts or a library's file.

`sigfactory assumed` prints this.

## Measured

Calls whose result has a type, off and on for the switch. The two columns are with types from bodies off and on.

| App | Types from bodies off | Types from bodies on | Constants typed |
| --- | ---: | ---: | ---: |
| CodeTriage | 1,320 → 1,329 | 1,403 → 1,412 | 7 |
| Writebook | 2,251 → 2,251 | 2,322 → 2,322 | 0 |
| Campfire | 3,294 → 3,294 | 3,334 → 3,334 | 0 |
| Lobsters | 7,071 → 7,120 | 7,184 → 7,233 | 69 |

Writebook had 48 and Campfire 68 under the first rule.
One line in each takes them all away: a `class_eval` of `"def #{name}"` in Writebook, and `public_send(direction, size)` in Campfire.
Neither writes a constant, but to know that, the rule must show that no one else calls the method around the line.

`test/probes/literal-constants/` holds reads that find another value than the constant's own, each seen on a booted shop, and controls beside them.
No such read has a type that its value breaks, with Steep and scarp, and the controls keep theirs.

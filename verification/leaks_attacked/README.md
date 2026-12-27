# `assumed --leaks`, attacked

The command says that a hand-written type with no row leans only on the other hand-written types and on what `assumed` prints. A form here has one line that Ruby breaks while the others hold, so that line needs a row.

    bundle exec ruby -W0 run.rb CHECKOUT forms.rb        # results, variables, 50 forms
    bundle exec ruby -W0 run.rb CHECKOUT arguments.rb    # parameters, 43 forms
    bundle exec ruby -W0 one.rb CHECKOUT forms.rb "push in class"
    bundle exec ruby -W0 state.rb CHECKOUT forms.rb arguments.rb

Give the form files with their full path. `MISSED` is a broken line with no row. `state.rb` compares the files before and after the command, and prints a digest of what `rbs` writes, to compare two checkouts.

## Found at c6ccf8d17

- **What comes into a list or a hash behind the line** (`push in class`, `push from outside`, `index write`, `concat`): `@l: Array[Integer]` with `@l << JSON.parse(text)` has no row. The rules give `::Array[untyped]` for the variable, and `Rules#wider` drops an arm with `untyped` in it, since "what has no type is asked for by its values". Only the value assigned is asked for, and `[1]` agrees.
- **An alias in the signature** (`alias y x` where Ruby has a `y` of its own) gives `y` a type and is no line of the list.
- `Struct member` is no miss: the command names it as `@v of Desk::Row`.

88 of the 93 forms are named. The command leaves each file under `sig/` and `.sigfactory/` as it was, and `rbs` writes the same for all 93 as at 1a35ad721.

## At f9cff5c20

All 50 forms of `forms.rb` and 42 of 43 of `arguments.rb` are named, the last one by its own name. `fills.rb` has 39 more ways to put a value into a list or a hash after the line, and lists of procs whose parentheses count: all named. Many stand on the rule's own word alone, with no place.

`checked.rb` has 62 lines whose value a check in the code seems to settle, and three controls where it does. At 9f645a6d5 two of them are missed: an `attr_writer` that a class below replaces, and an argument checked by a `===` that the code replaced. Both have a row at f9cff5c20.

## At bce4af1f7

`named.rb` has 31 more lines for a parameter that no call reaches, or that something calls by its name. All 30 that Ruby breaks are named, and the one that holds has no row. The four older files answer as they did at 92b0f154f. The one row that goes away for a parameter with no caller, "what else the rule says ... was not asked", gives way to one that names the def.

## At 2769812de

This head counts a parameter as stopped at the entry when the first statement of the method is `raise unless String === item`. `entry.rb` has 73 forms in which such a check stands and the body still reads another value, or, in the three controls, does not. `entry_kept.rb` has 20 for the instance variable that `initialize` writes behind the check. Before the change (49aa0464e) every broken form has a row. At 2769812de 13 forms of `entry.rb` lose theirs:

- **The local gets another value where no statement shows it**: text given to `instance_eval` or `class_eval`, `eval` called through `send` or `__send__`, and a block or a proc of the method whose `binding` another method writes through.
- **Another body answers the call**: `def` in a `class_eval` block, `define_method` on the class, `alias` and `alias_method` over the name, a def in `Class.new(Desk)`, and a def on one object.
- **The check of a list does not run**: `item.each { |n| raise unless String === n }` where a module that is prepended to `Array` has an `each` of its own.

A changed `raise` or `===`, reads ahead of the check, `rescue`, `ensure`, and a plain write behind it all keep their row.

## At 75eac92fa

All of `entry.rb` and `entry_kept.rb` is right. `entry_replaced.rb` has 127 more forms, most of them other ways to put a body, a `raise`, or a class test in the place of the one that the text shows. Eight lose their row, and all have one at 49aa0464e:

- **`initialize` of a class below**: written as a def, with `define_method`, in a late `class_eval`, through an included or a prepended module, or as an alias. The checked `initialize` of `Desk` counts as stopped at the entry though `Low.new(7)` runs another body. The same forms for an ordinary method keep their row.
- **`Desk.send(:prepend, M)`** where `M` has an `initialize`.
- **A constant of the class, opened through another name**: `Other = Desk; class Other::Card; end` puts a new class behind the `Card` that `Card === item` reads in `Desk`.

## At d650d107b

All 220 forms of the three files above are right, the eight of the last section too. `entry_below.rb` has 188 more: every form of `entry_replaced.rb` that gives `take` another body, asked of `initialize`; 26 ways to make the class below; modules with a checked method and their hosts; bodies of `Enumerable` and `Comparable`; and a body in a file other than `lib/desk.rb`. 47 lose their row, and all have one at 49aa0464e:

- **`initialize` of a class below whose superclass is no settled constant** (14): `Low = Class.new(Desk)` and then `class Low`, `Other = Desk; class Low < Other`, `class Low < Names::Base`, `class Low < base`, `KINDS[:desk]`, a condition, `const_get`, `Low ||= Class.new(Desk)`. The same forms for an ordinary method or a class method keep their row.
- **A checked `initialize` in a module** (7): `class Desk; include Tray; def initialize(item) ...; end` runs the body of `Desk`, or of a class below it. The same forms for an ordinary method keep their row.
- **A body in a file that the check does not read** (24): `test/low_test.rb`, `bin/low`, `Rakefile`, and others open a class below, or the class itself, for `initialize` and for an ordinary method alike.
- **The class of the check** (2): `class << Desk; class Card; end; end` for a method written in `class << self`, and `Other = Tin; class Other::Card; end` for `Tin::Card === item`.

These are plain projects. In a booted copy of the shop, three of the forms (a class below in `test/`, in a Rake file, and below `Names::Base`) keep their row.

## At 0570d4a27

All 408 forms of the four files above are right, the 47 of the last section too. `entry_far.rb` has 173 more. 13 of them lose a row that 49aa0464e has, in code that a project may hold:

- **A class below that a text makes** (6): `eval("Low = Class.new(Desk)")` or `eval("class Low < Desk; end")`, and then `class Low` with a body of its own. A text put together from parts keeps the row.
- **A constant of a library in front of the app's** (7): `class Parser; end` at the top, `Parser === item` in `Desk`, and `class Desk; include JSON; end`. Ruby then asks `JSON::Parser`, and the checker says `::Parser`. The same with `Process` where a block or a test includes it.

Five more forms have no row at either commit: a file in `test/` writes the variable that a checked `initialize` sets (`kept, in a test`). Not counted against the command are bodies in `tmp/`, `log/`, `sig/`, and `node_modules/`, in the Ruby part of a shell script, and in a template that no text runs (18 forms).

In a booted copy of the shop, a method of eleven classes was given another body from `test/`, `spec/`, `bin/`, `script/`, `vendor/`, `db/seeds.rb`, a Rake file, an initializer, `lib/`, a model, and a file at the root: each keeps its row. So does `Request === item` in a class that includes `Rack`. The two controls lose theirs, as they should.

## At 02237809e

All of the five files is right but for the 18 forms that do not count and the five of `kept, in a test`, which have no row at 49aa0464e either. In the shop every replaced body keeps its row, and so do the two controls, since a mixin whose target the texts do not show stands in it: a check by a short name does not count there, and one by `::String` does.

`entry_mixed.rb` has 14 more forms of the second cause. Two have no row, and are left for a later change: `Desk.class_eval("include JSON")`, a mixin in a text, and `Desk.extend(JSON)` for a method written in `class << self`.

## At 97604e9a2

The six files are right but for the 18 forms that do not count: `kept, in a test` and the two forms of `entry_mixed.rb` have their row now. `reasons.rb` has 42 writes of the variable from `test/`, `Rakefile`, and `bin/`, in 14 spellings, all named, and 14 forms of what a row says about a check that does not count.

One advice is wrong, and following it can hide a leak. For a class in a module, `module Shop; class Desk; def take: (Card item)` with `Card === item`, the row says ``Use `::Card === item` ``, though the type is `Shop::Card`. Followed, a right value raises NameError, or is refused where a top-level `Card` exists. There the top-level `Card` passes, and the row goes away, since the command compares the two names as they are written; that part is so at 02237809e too. The same for a `Card` inside `Desk`. For a top-level type the advice is right, and the row goes away.

## At 9c4587040

The seven files are right but for the 18 forms that do not count. For a type that means `Shop::Card` or `Desk::Card` the row names that class and no longer advises `::Card`, and a check by `::Card` there keeps its row. The rows of the two copies of the shop are the same, text for text, as at 97604e9a2.

## At 7f47b4bbd

This head counts a check that spells the whole name of a class in a module, `raise TypeError unless ::Shop::Card === item`.
`qualified.rb` holds 804 forms: the forms of the entry files again with such a class and such a check, ways to put another class behind the name or another answer behind its `===`, and the same change in 30 kinds of files.

- 706 forms that break the type are listed, and 20 that hold have no row. 16 hold and keep a row, which is the safe side.
- 26 forms break the type without a row. 15 are the files that do not count (`tmp/`, `sig/`, `log/`, `node_modules/`, a template), and 4 have a second gemspec, with which sigfactory reads no project at all.
- The last 7 are a file such as `Dangerfile`, `.simplecov`, or `tools/swap` with no Ruby ending and no first line, whose whole text is `Shop::Card = Class.new`. sigfactory takes such a text for settings. One more statement in the file, even a `require`, brings the row back. The head before this one misses the same files for a check of `::Card`, so this is no new miss.
- The seven older files say what they said at 9c4587040, but for the one row that this change means to remove, `nested: ::Shop::Card checked` in `reasons.rb`.
- In a booted copy of the shop, 12 such classes lose their row when nothing changes them, and keep it when a file of `app/`, `bin/`, `db/`, `lib/`, `lib/tasks/`, `script/`, `spec/`, `test/`, `vendor/`, the root, or an initializer writes the constant again.

## At 6146b5025

This head reads a file again whose whole text is the assignment of a constant, where it has no ending or one of Ruby's or a template's that sigfactory reads.
`settings.rb` holds 170 forms: such a text in 44 places, alone, with another class of the project, and behind a `require`; other ways to write the line; and files of the same look that say nothing of the class.

- 33 forms that the base missed are listed now, and none that was listed is lost. 123 of the 159 forms that break the type are listed.
- The 36 that are left are such a text under an ending that Ruby does not read by itself (as `.txt`, `.conf`, `.ini`, `.tt`, `.env.local`, `.podspec`, `.god`) or under a rarer template's (`.jb`, `.arb`, `.axlsx`, `.prawn`, `.ruby`). One more statement in the file brings the row back.
- 9 of the 11 files that say nothing of the class leave the row away, `RAILS_ENV=development` in `.env` among them. `Card=1` in `.env` and a `===` of another class in `docs/` bring a row that is not needed.
- `qualified.rb` misses 19 forms in place of 26: the 7 files at its end are listed. The seven older files and two booted copies of the shop say what they said, and so does a copy with an `.env`, a `Dangerfile`, and an example in `docs/` that assign constants of their own.

## At 5ba0c3470 and the four changes beside it

`writes.rb` holds 44 forms of a wrong value written to a variable with a hand-written type, most of them one beside another.
The change names the line of each such write in place of a row with no line.
In four forms the row now names the class's own write alone, though a module, or a class below, writes a value of the same type: `and in a module`, `and in two modules`, `and in a module of the class below`, `and below, may be nil`. Before, a row with no line stood for all of them.
The other forms keep a row for every write that had one.

The eight older files give the same rows before and after the five changes, and so do two booted copies of the shop.
In 14 of 14 places where a report took an earlier answer of the checker again, a new run of the checker gave the same bytes.

## At cc5fef486

Where a module or a class below writes the same type to the variable, the row with the line now has a second one beside it with no place, which says that other classes or modules may write there too. The four forms that lost that row have it again, all 44 forms of `writes.rb` that break have a row, and the rows of the two copies of the shop are the same.

## At 978b679c8

Four changes that make the command faster (99e8b05f6, 553866915, 2db995f77, 978b679c8) give the same rows, text for text, as 542930130 before them: the 821 forms of the eight older files, 80 programs of `at_random.rb` (`RSEED` 1 and 2, 40 each), and two copies of the shop, there with `--roots --with-inputs` too. `rows.rb` prints the rows to compare. As a check of the comparison itself, a copy that keeps the old index of names after a site is removed gives other rows for the programs of `at_random.rb`.

## At c640db77c

The changes from 63653260f to dc7013314 make the command faster and give the same rows as before them, on all the form files here and on `at_random.rb` and `at_random_guards.rb`, whose programs have checks at a method's head and before calls, with one file a class.

`one_line.rb` has 29 forms: several defs that start on one line, and the types of block and trailing parameters. At dc7013314 a `yield` in the first of two defs on a line has a row with no place, and the row about `is_a?` stands at the other method. At c640db77c each has its own place, and all 28 broken lines have a row. Types of a block are now told apart by their position, so the closing line may count more types with a leak than before for the same rows.

## At 09e8fd174 and 140f1a120

`dual.rb` has 29 forms of a method written once for the class and its objects, as `def self?.label: (String x) -> String`. At 43f2c2042 six forms lose the row about `Desk.label`: a module with `module_function`, one with `extend self`, a class below, two calls on self in a class method, and a list of classes. At 09e8fd174 each of them has it again, and a class with no body of the other side has a row too. The two forms with a rest parameter and with overloads have no row before or after.

`preview_lines.rb` asks `--leaks --preview` for each line of two signature files alone, with no saved results, with fresh ones, and with stale ones. At 140f1a120 each answer is the one of 3906aed33, and holds the rows that the whole preview gives for the line. Run it as `ruby preview_lines.rb CHECKOUT` in the bundle of the checkout and compare what two checkouts print.

## At 6c87178b3

`from_the_root.rb` has 10 forms of a signature that opens `::Desk` inside another module or class. At 1b38791c2 eight of them name a class such as `Outer::Desk` in the row, and the form with a result has no row. At 6c87178b3 each row names the class that the signature opens.

`written_variables.rb` puts 28 ways to write an instance variable in 21 places of a program, for five names, and asks `Reading::Writes` for the write. Of 2,625 programs, 1,983 are missed at 1b38791c2 and 355 at 6c87178b3. What is left is `rescue =>` with a tab or a line break before the variable, and code in a string where the write is no plain assignment. Run it as `ruby written_variables.rb CHECKOUT` in the bundle of the checkout.

The older files give the same rows as before, but for `settings.rb`, which has the rows of 1b38791c2.

## At eaca20cff

`written_variables.rb` misses 100 programs in place of 355. All of them hold the write in a string of code: an operator such as `**=` or `<<=`, a multiple assignment, `rescue =>`, `for`, and a line that goes on after a backslash.

`random_owners.rb` surveys the methods of random classes and modules, one line a seed. The seeds 1 to 80 give the same lines at 6c87178b3 and at eaca20cff. `indirect_writers.rb` has 14 places that call a writer with no plain call in the text, such as `d.plain ||= 1` and `d.plain, x = 1, 2`, and each has a row. In the older files, the row about an attribute writer now names its line.

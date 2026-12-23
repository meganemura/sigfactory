# Does a later definition replace only the names it holds?

The rule under test: a module that some code puts into a class the text does not name can define only the names that the module holds, so the defs of other names keep their type. Until now one such line took every type of an app away.

Asked of f9302bfa5 on Ruby 3.4.10 and Active Support 8.1, with inference on.

## The rule holds

- `runs.rb` writes programs at random: two classes, up to three modules with 46 kinds of body items (defs, macros, mixins into each other, hooks, `class_methods`, evaluated bodies), and up to three lines that put a module into a class, a module, or a singleton class that the text does not name. Ruby loads each and says which defs a call still reaches. 31,400 programs; 9,400 of them replace a def, 9,800 leave a def typed. Every miss has one cause, the first of the next section, and main has it too.
- `parameters.rb` asks the reader of the names that callers write. 66 texts: 24 bodies that may give the parameter another value in the method, 42 ways to call it. No name that Ruby sends is missing from an answer.

`SIGFACTORY=<checkout> bundle exec ruby -W0 runs.rb 6000 21`; `RECEIVERS=0,1,2,3,4,5,7` leaves the singleton classes out.

## What is left, on main as well

1. **The receiver is a singleton class.** `side = Box.singleton_class; side.class_eval { def label = "m" }`, and `side.define_method(:label) { "m" }`. The names count for the instance side alone, so `Box.label` keeps its type. A prepend there counts for both sides.
2. **An include after the class was made, where the def is inherited.** `Sub.include(Extra)` in a method, `kind.include(Extra)`, `row.singleton_class.include(Extra)`, `class << row; include Extra; end`. `Box#size` keeps its type for a Sub, or for the row. `kind.prepend(Extra)` is counted.
3. **An extend of a class.** `row.extend(Extra)` counts for the defs of objects and not for class methods, so `Sub.label` keeps its type. A concern that is included late brings its class methods the same way.
4. **A file the check leaves out.** `row.extend(Extra)` in `app/models` counts, the same line in `lib/` does not.

One condition closes the four: what the rule says of `prepend` holds for `include` and `extend` too, wherever the call does not stand in the body of the class at the boot. The names of the module, and of its `ClassMethods`, count on any class, on both sides, in every text of the app. With "any name" that would have cost every type; with the names alone it costs the defs of those names.

`late_cases.rb` (plain projects) and `shop_cases.rb` (the booted shop; `GROUP=late|sides|rows|evals`) hold them, for `bin/probe`. Columns, associations, `persisted?` and relations of a model that a late module replaces are untyped, as they should be.

## A name that one library file writes and another sends

`library_names.rb` holds 93 ways in which a library's file may call a class method of the app under a name that another of its files writes. Ruby loads both files and calls, and the reading of the libraries (`LibraryCalls`, `LibraryValues`) is asked for the same two texts. On the sixth version of the rule it sees 51, stays quiet at one that calls nothing, and misses 41. They fall into three kinds.

- **The name comes from a constant, but not by its plain value.** A pattern (`NAMES => [name]`, `case NAMES in [name]`), `const_get`, `constants.each`, a lambda kept in a hash (`VIA[:rows].call`), a global under an `alias`, `class_variable_get`, `const_missing`. The rule says that it covers these. One statement does: a name counts as any the libraries spell when the call it comes from starts at a constant, a global, or a class variable, whatever stands between. Of 3,788 files in the gems of the shop, 705 sends take a name that is not written at the send, and one of them comes that way, so it costs no type there.
- **The name is handed on.** By an argument, in an object, through a method of the same module or a local. 566 of the 705 sends are of this kind (a local, a method, an instance variable, another call), as in Active Record and Action Pack, so to count them would leave nearly no type in an app. That is a premise and not a finding: *no library is given the name of a method of the app by one of its own files and calls it with other arguments than the app's code shows.* It carries most of the results that the rule gives, so `sigfactory assumed` has to name it, with the types that rest on it.
- **The name is computed in whole.** `"load" + "_rows"`, `join`, `format`, `delete_suffix`, also in one file. The same premise covers them.

    SIGFACTORY=<checkout> bundle exec ruby -W0 verification/named_prepends/library_names.rb

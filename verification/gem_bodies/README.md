# Forms against types read from gem bodies

A trial reader follows a method's text with the types its caller hands it, on into the bodies of gems, and gives a type where the rounds leave a place untyped. The reader is not in this repository. The forms here ask it, and `sigfactory rbs`, for the type of one method each, beside the class of what the method gives when it runs.

## Run it

```
READER=<folder of ev.rb> CHECKOUT=<a checkout of sigfactory> bundle exec ruby run.rb forms/*.rb
```

- `--only WORD` picks forms by name, `--no-main` leaves sigfactory out, and `D=5` prints the reader's way.
- `BARE=1` writes the signatures with no types from bodies. The reader then stands alone, as it does where the rounds gave nothing.
- `snapshot.rb` writes the lookup of names for one file with no Rails.
- `rails_forms.rb` goes into a copy of the shop as `app/services/gb.rb`. `bin/rails runner 'puts Gb.real'` gives the real classes, and the reader's own snapshot script gives its lookup.

A name that starts with `control` is the same shape with no trap. A control that is not `ok` means that the run tests nothing.

## Result

166 forms on sigfactory ebf77faf4, Ruby 3.4.10: the reader's type does not hold the value in 97 (`forms/second.rb` has 10 of them, one printed as `ERROR` for its class name), holds it in 59, and is untyped in 10. All controls hold. `sigfactory rbs` is wrong in two, `allocate` and `an ended branch wrote, then rescue`. In 30 of the 87 it writes a type that holds.

With `BARE=1`, five more forms are wrong, all by causes in the list below: a `break` value, a method that `initialize` calls before the write, `self.class.kind`, and class methods that a class below defines again.

## Conditions a build has to meet

1. A statement whose value nobody reads still runs: a called lambda, a method on self that writes a variable, a method that fills a list.
2. The locals of a branch that ends by `next`, `break`, `raise`, or `throw` reach the end of the loop, the rescue, or the block.
3. A block is read until its locals settle, and its parameters take what it gave before (`inject`). A loop is read until it settles, its test included.
4. A rescue starts from every value a local held in the body, and `retry` starts the body again from the rescue. The same holds for `ensure`, for a rescue modifier, and for a variable that a method called in the body wrote before it raised. `rescue *LIST` gives an exception of any class.
5. A block or lambda that a method keeps, or that lies in a list, may run at any later point: what it writes stays open, and what it reads is every value of the local.
6. A list, a hash, a set, or a keyword hash is known only while no other name, argument, block parameter, or variable holds it. `tap` and `each_with_object` change what they are given.
7. An empty list gives no value only while it is surely empty. A method that gives no value never ends the way that calls it on that ground alone.
8. A variable that `initialize` writes is surely written only with no exit before it, in each class below that has its own `initialize`, and with no read before it.
9. Writers are followed by every spelling: a multiple write, `::`, an operator (the result, not the operand), a rescue target, an alias, a send.
10. An attribute of `ActiveSupport::CurrentAttributes` has its `default:`, and is written on any receiver, by `set` with a hash, and by a module that the class includes.
11. The method that is asked may get a block, though no caller is read.
12. A name that the reader answers itself (`dup`, `nil?`, `!`, `send`, `tap`, `raise`, `fail`, `loop`, `exit`) and a name that RBS answers are looked up first.
13. A test of a module or of `instance_of?` keeps the objects of the classes below. `===` of the app's own decides nothing. `&.nil?` and `&.blank?` are not true for nil.
14. A splat calls `to_a`, a multiple write calls `to_ary`, and `for` calls `each`.
15. `while` gives the value of `break`, `loop` gives the result of StopIteration, a `return` in `define_method` gives the call its value, `&&=` gives the old value where it is nil, and `_1` beside `_2` is the first of the pair.
16. A class's own variable takes the writes of the class body and of every later method, whatever the boot shows.
17. The writes of a variable include the modules that a class below mixes in, a module one object gets, a class that `Class.new` makes below, and a method that was removed or kept as an object.

## A reader that follows no order

`forms/strict.rb` (60 forms) is aimed at a second reader, in which a local holds all of its writes, contents of lists are never known, and a block's self is known only where the method that takes the block just yields. On the 166 forms above it is wrong in 8: a method written again or given to one object while the program runs, `undef` with `method_missing` below, and `allocate`. On these 60 it is wrong in 39.

## The reader in lib/

`SIGFACTORY_READ_BODIES=1` turns on `lib/sigfactory/reading.rb`. `lib_reader/ev.rb` asks that reader directly:

```
READER=lib_reader LOOKUP=<checkout>/lib/sigfactory/booted/lookup.rb CHECKOUT=<checkout> bundle exec ruby run.rb forms/*.rb
```

`LOOKUP` makes the snapshot with the code that the booted app runs. A definition that the text runs later is left out by `Redefined`, as `Workspace` does it.

`shop_run.rb` runs `shop_forms.rb` over the whole path, one booted copy of the shop a form: the class Ruby gives, the type with the switch, and the type without it.

At sigfactory 4373577fe, one of the 226 forms above is wrong, `allocate` called outside the texts, and it is wrong without the reader too. With `BARE=1` it is the one wrong form too. `forms/head.rb` holds 64 new forms. Its causes, each with a way out:

1. A string key counts as a keyword (`pick('a' => 's')`). Only a symbol key does.
2. `super` in a method reached by an alias looks for the alias. Ruby looks for the name the def was written with.
3. A body whose value is unknown is not read again, so the variables it writes keep the first round's part of a chain. Read it again, or make those variables open.
4. An object that YAML or Marshal builds holds any class in any variable.
5. `&`, `|`, and `^` of an Integer ask `coerce`, as `+` does.
6. `Exception#message` calls the object's own `to_s`.
7. A method given while the app boots to one living object (`def (Rails.backtrace_cleaner).remove_silencers!`, `extend` in `to_prepare`) is in no class of the lookup, and the definition is then dropped as one the boot ran. Keep the definitions on an object among the late ones, or put the singleton classes of living objects in the lookup.
8. A writer that a library makes by a send of a computed name (`attr_internal_writer`) is not seen: `action_has_layout?` is `true` and `self.action_has_layout = false` makes it false.
9. `class << self` in the block of `included` is read as the module's own singleton class. Self there is the class that includes: `local_stored_attributes` is `nil` and holds a Hash after `store_accessor`.
10. RBS's annotation `%a{implicitly-returns-nil}` is not read: `Module#name`, `Exception#backtrace`, `Array#first`, `Hash#[]`, and 17 more of Ruby's core can give nil.
11. A method of a module is read only for the classes that had the module at boot. Where each of them writes its own, the module's body is never read, and a class made later gets it.
12. `initialize` reads a variable above its write (`@late = @early; @early = ...`), and only the reader knows the type of the variable: nil is left out. With `BARE=1` two forms show it, and `shop_forms.rb` has it over the whole path. Read by a method that `initialize` calls, it holds.

Way to find 8 to 11: put the names of all methods the booted app holds in one file of the app as words, so that each typed library method gets a row, then run the app with a TracePoint on `:return` and compare each value with its row.

## Second round

At 973e31c34 every form of `forms/*.rb` holds or is untyped, with the types of the rounds and with `BARE=1`, but for `allocate` called outside the texts, which is wrong without the reader too. `run.rb` prints WRONG for `2 ** -1` and `(-8) ** 0.5`, whose type `Numeric` holds the value. All 13 forms of `shop_forms.rb` hold or are untyped.

`forms/targets.rb` holds 42 forms of a statement with several targets (`@a, @b = x, y`). None is wrong.

Of 634 library methods typed in the shop, 463 ran, and none of their 164,398 returns falls outside the type. 171 did not run.

## Third round

At 8d3e55ed5 the reader keeps the bodies of an answer that came to an end for the next question. `order_run.rb` asks one reader the methods of each form of `order_forms.rb` in every order and compares each answer with a fresh reader's. Three forms get a wrong answer: a body read in an early round, with an argument that a later round no longer has, is kept with the value it had then, before its own calls had theirs. Kept are to be the bodies that the last round read: `@done.update(@bodies.slice(*@seen))` in `Reader#settle`. With it, every order gives one answer.

In the shop the wrong answer came from the reader, and the rounds after it wrote the right type in the four forms tried. The 635 library methods of the shop, asked in four random orders, gave the same types as a fresh reader, with and without the change.

All the forms of the second round give what they gave. Of 634 library methods typed, 463 ran, and none of 164,932 returns falls outside its type.

## Methods replaced and modules mixed in after the boot

`late_forms.rb` (28 forms) and `hook_forms.rb` (8 forms) hold groups for `verification/constant_elements/shop_groups.rb`: a method of the app's class calls one of a library, then a second method replaces what the library's body stands on, or mixes a module in, and the first one runs again. At b22341f01 no written type misses the value that Ruby gave, and at dc54951b6 the 28 forms give the same types. Three forms raised an error of their own and count as not tested: another object in Rails, and the two that mix `ActiveModel::Conversion` into a class with no `persisted?`.

What a library's module does in its `included` hook is not read by `Reading::Late`: it is asked for its own instance methods and those of its `ClassMethods`. The forms show no wrong type from it.

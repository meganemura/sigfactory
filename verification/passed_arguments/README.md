# What a call passes to a parameter

Forms against the rules that type a parameter from the arguments of its calls: `self` passed on, a call with a splat, a literal on a doubted line, a bare call in a block of `Data.define`, a call that Ruby or Rails makes, and a call in a script or a test.
Each form of a `*_cases.rb` file is a project of its own: `bundle exec bin/probe --checker scarp FILE`.
`ruby library_and_file_callers.rb` writes `g/`, one shop a form, each beside a typed control. Run it with `--env SIGFACTORY_CLOSED_WORLD=1`, since the parameters of public methods have no type without it. `SHOP=<a copy of the shop with its database> ruby real.rb g/NAME_shop_cases.rb` prints the real value.
`SIGFACTORY=<checkout> ruby why.rb FILE PATTERN` prints the type of each parameter, or why it has none.
`ruby ruby_calls.rb` shows which calls from C bring a keyword.
`yield_forms.rb` runs with `run.rb` of `../any_value`.

At commit 1052ccec50fa5da4e35c87707415da067cc4f605 (the first two files at ac7de6b4175c629d29d496f8908e7ff095846827), Ruby 3.4.10, scarp:

- `open_cases.rb`, wrong: a block of `count` on a receiver with no known type, which a builder of any name runs on itself; `self` in `class Array`, written with no arguments; `stow(label: 1, label: n)`, which keeps the first literal.
- `self_cases.rb`, wrong: the default value of a singleton def beside another call of the name on its line. The row BasicObject says HOLE since the expression reads an id, not the object.
- `library_and_file_callers.rb`, wrong with the closed world, and on 57a1d3f0 as well: `before_ship STAMP` and `after_ship STAMP` after `define_model_callbacks :ship`, where Rails calls `STAMP.before_ship(record)`; `attribute_method_suffix "_zapped"`, where Rails calls `attribute_zapped("code")`.
- The splats, the blocks, the calls in scripts and tests, and the keywords from C gave no wrong type.

At commit 212737b1a44db255fe93c37fd5b32eb48266ebd3, same Ruby:

- `open_cases.rb` and `self_cases.rb` have no wrong type, with both checkers. `fix_cases.rb` tries ways around those fixes: none for `self`.
- `ruby macro_callers.rb` writes `g/` as above. Still wrong with the closed world: `set_callback :ship, :before, STAMP`, and `Rec.before_ship(STAMP)` or `Rec.attribute_method_suffix("_zapped")` written outside of the class.
- `key_cases.rb`, wrong here and on 57a1d3f0: a local that takes the value of a doubted one (`m = n; held(m)`, where a block writes `n`), with both checkers for the shorthand; and `stow(label: 1, k => :s)`, where the computed key names the same keyword, with scarp only.
- `data_names.rb` with `SIGFACTORY_SEEN_CALLERS=1`: read the parameter `held` with `why.rb`, since `send` of a computed name takes the type of the variable for another reason. Wrong: `method(:send)[:held, :odd]`, also through a local, a default value, and `curry`, where `[]` calls a method object and `:held` is a method's name.

At b23b6fe5256239583e95fc97471684189cdfd698, with both checkers and no switch:

- `fold_and_new_cases.rb`: keywords handed to a method that names none, and a `new` on self that the checker did not resolve. The rows named `fold` have no wrong type. The four wrong rows (`new sent`, `new by an own new`) run `new` of the class by its name, which is the gap of the next file.
- `sent_new_cases.rb`, wrong on main (cc7d7bbc1eefb08253fc8ffce4f5e8884e19e17f, scarp) as well, 13 of 14 ways: `StowBox.send(:new, "x")`, `StowBox.method(:new).call("x")`, `["x"].inject(StowBox, :new)`, and the like. `initialize` keeps the type of the other calls, since `Parameters.opening` looks for the name `initialize` among the symbols and strings, and not for `new`.
- `named_new_cases.rb`, 34 rows, at 1f96c4a91c65ca3430f2f7198fff52d96f2ca395, which closes all of `sent_new_cases.rb`: 14 wrong rows, where the name of a send on the constant `StowBox` comes from a value (`StowBox.public_send(way, "x")`, also with a name joined in place).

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

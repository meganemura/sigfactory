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

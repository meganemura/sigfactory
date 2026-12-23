# Defaults that are no literal, and an argument that leaves the overload open

`forms.rb` writes 39 forms of a default into `s/`, and `overload_forms.rb` 22 forms of a call whose untyped argument leaves the overload open, each a shop of its own beside a typed control. In an empty folder:

    ruby <this folder>/forms.rb
    bundle exec bin/probe --checker scarp --env SIGFACTORY_CLOSED_WORLD=1 s

The rows state `:odd` for the run-time value, so HOLE only says that a type stands there. `../real.rb` prints the real value to compare it with.
`f_column` is broken: it opens a model that another form's file declares.
`plain_cases.rb` and `o_private_shop_cases.rb` state the real value.

At 04ab4f9151132940cdd6e3aa76114135c7db04b4, Ruby 3.4.10, wrong:

- `b_shadowed`, `b_shadowed_lambda`, `b_shadowed_block_local`: the default reads another parameter, and a block in it has a parameter of the same name. The type is that of the method of the name, `Integer` for a String.
- `d_before_write`, `d_before_write_group`, `d_before_write_then`: `initialize` calls the method before it writes the variable that the default reads. `Integer` for nil, where the same read in a body gives `Integer | nil`.
- `o_block_outer`, and `o_private_shop_cases.rb` with no switch and with both checkers: the overloads return one type and hand the block different ones. A local keeps the block's value, and the parameter that takes the local has the type of the overload the checker chose. At a0ca885b8, before the change, it has no type.
- `o_block`, `o_block_number`, `o_lambda`, `o_buffer`, `o_block_pass`: wrong at a0ca885b8 as well.

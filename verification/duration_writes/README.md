# A Duration written to a library's number

`http.open_timeout = 1.hour`: Net::HTTP keeps the Duration, and its signature says that the reader gives a Float or an Integer. `forms.rb` writes 37 shop cases, one a form: ways to read the number back with no plain call of the reader in the text, blocks of Timeout.timeout, and calls on a value with no type. `real.rb` prints what Ruby gives for each.

At commit 704e867e6, with scarp, these are wrong:

- `symbol_block`, `then_symbol`, `uri_select`, `uri_first`: the reader's name stands in `&:open_timeout` or as an argument (`uri.select(:port)`). Untyped at b4cee0eb1.
- `read_in_another_def`, `multiple_write` (`http.open_timeout, rest = 1.hour, 2`): wrong at b4cee0eb1 and on main at 1ef7875cc too.

The probe also prints HOLE for `value_of_write_in_list` and `other_reader_in_template`, since each form states `:odd`; their types are right.

At commit cdaacf977 a reader's name is held wherever a text spells it, and all six forms above are untyped. Fourteen more forms write the Duration in another way. Still wrong there and on main at 1ef7875cc: `write_by_add`, `write_by_add_here` (`http.open_timeout += 1.hour`), `multiple_write_of_local`, `multiple_write_lines`, `for_target`, `sent_write` (`public_send(:open_timeout=, 1.hour)`). `multiple_write_nested` is wrong at cdaacf977 and untyped on main for another reason. The two forms of `||=` test little, since ssl_timeout has no type of its own.

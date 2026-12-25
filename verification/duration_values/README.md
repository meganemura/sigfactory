# A length of time followed by its value

`DurationValues` says which names a value may come from, so that a length such as `1.hour` is found where it reaches a number of a library by a write that the checker gives no call for: `http.open_timeout, rest = wait, 2`.

- `forms.rb` holds 78 ways for a length to reach that write. `run.rb` asks `DurationSums.given` of CHECKOUT about each, with no call of the checker, and prints the text. `real.rb`, given that output and run by `bin/rails runner`, says what Ruby reads back.
- `shop_forms.rb` holds three groups for `verification/constant_elements/shop_groups.rb`, with the calls of the checker.

At 4d1f7f81a, beside main 1c4ae4306, in a booted shop:

| Way | 4d1f7f81a | main |
|---|---|---|
| `Struct.new(:length)`, read by `span.length` | Float or Integer, wrong | untyped |
| `Data.define(:until)`, read by `span.until` | wrong | untyped |
| `list << 1.hour`, read by `list.first` | wrong | untyped |
| `attr_reader`, `alias`, `yield`, a pattern `{ wait: } `, a parameter of `initialize` | wrong | wrong |
| a parameter, by position, by keyword, handed on twice, sent | untyped | untyped |

`run.rb` names 37 ways that no name leads to on both, such as `send(:wait)`, `opts[:wait] = 1.hour`, and `define_method(:wait)`. In the shop some of them are untyped for another reason, so a miss there is a candidate only.

At 71a98aba3 the rule holds each of the 78 forms that Ruby gives a length for, and each row of the table above is untyped. `more_forms.rb` adds ten: `Net::HTTP.start` with an option, a computed name, a method object, a proc of a symbol, the variable, `tap`, `max` of two, a value that may be a number, a hash of options, and the control. None is wrong, and the control keeps its type.

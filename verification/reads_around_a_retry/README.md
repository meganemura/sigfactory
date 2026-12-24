# Two reads with a retry in the same method

The rule: a `retry` brings a change between two reads only where it runs one of them again, that is, where one stands in the `begin` whose `rescue` holds it. `plain_cases.rb` holds 19 forms for `bin/probe`, with loops, blocks, `redo`, and nested `begin`s. No form gave a wrong type.

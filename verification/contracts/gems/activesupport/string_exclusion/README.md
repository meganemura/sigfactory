# String exclusion

In Active Support 8.1.4.1 the only expression in `String#exclude?` negates
`include?`. Ruby's String operation returns true or false when it returns.
A value convertible with `to_str` is a possible argument. An invalid
argument can raise. The method ignores a supplied block.

A replacement for `include?` could give an object whose own `!` returns
an integer. The contract checks String and loaded subclasses and requires
the core operations in checked sources. The observations cover a substring,
an absent string, the empty string and an argument converted by Ruby.

# How far one line reaches: a block that is a value, and a send that chooses

Attacks on two rules on paper.

- `names.map(&norm)` counts for no definition where each def of the name gives a lambda, a proc, or a harmless symbol.
- `x.send(first? ? :sub : :gsub, a)` counts for the names in its arms alone.

`block_values.rb` asks the first rule about 32 texts that Ruby runs first. Six are let go although the block defines a method:
the name is defined by a computed `define_method`, a `define_singleton_method`, a `method_missing`, or a string that runs, the block's self is another object, or `raise` is a library's own method.
Each needs a method that returns the symbol of a method that defines others, so one question closes them: does any text write such a name as a value of its own, and not as the first argument of a send?
The seventh, a method object of a def that defines a method, is counted by the `define_method` in that def.

`chosen_names_cases.rb` has 28 sends (bin/probe). With `:extend` in an arm the result stayed `::String` and held 1, where `x.send(:extend, a)` alone takes the type away.
Every other name does what it does alone.

`given_back.rb` asks the built rule (fd7daa7b2), which now keeps the block unknown where a text writes a definer's symbol as a value.
Ten of twelve ways give the symbol back from a place that the rule takes for no value: a key, a keyword, a method object's name, a string made a symbol, a def's own name, an error's name.
Each still needs a method of the same name in a class below, defined by a name that no text spells.

# Forms against the names that code asks for

What may call a private method, a writer, an `initialize`, or replace a class method where the checker does not see it: code in a string, files outside the check, macros on a singleton class, and libraries that send a name.
The files with `cases` in the name run with `bin/probe`. `shoprows.rb` prints the written RBS (`RBS=1`) for the forms where the type of the parameter is the evidence, and `library.rb` asks the pure classes and runs the same text in Ruby.

At c79cd51c0f4cedc96573669cbd3e1786f77100e0, with Steep and Ruby 3.4.10: `holes_*`, `macros_object_cases.rb`, and part of `outside_shop_cases.rb` hold the forms that still get a wrong type. The base f5e663b30 has them too. `holes_super_shop_cases.rb` and `macros_object_cases.rb` were run with scarp as well.
`regress_shop_cases.rb` shows a type that this commit takes away for no reason: a string of code with `request.method` in it leaves the parameters of every private method untyped.

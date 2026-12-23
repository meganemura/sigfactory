# Calls that are handed `**options`

Both files are for `bin/probe`. `cases.rb` has 76 calls whose value comes from another overload than the first; `type_parameter_cases.rb` has 16 whose method has a type parameter that a keyword of the splat may fill as well as a plain argument.

At commit 5f8f438af37ffc845931848af5e5f6181d187626 with scarp 0.4.2, one of the 76 is wrong, `a type parameter, either`, and 10 of the 16. There is one overload, so all agree, but its type parameter takes the class of the plain argument: `either: [T] (T, ?size: T) -> T` with `either(1, **options)` is `Integer`, and gives "x" for `size: "x"`. At 27296f635 two of the 16 are wrong already: the hash made at the call, and the `super`.

With Steep one is wrong at the same commit: `either(1, size: value)` with a value of no known type.

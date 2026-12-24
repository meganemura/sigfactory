# Calls that hand on nothing, and nine small rules beside them

The rules ran on ee5d605c2, against its base 265776143.
The files have the form of `bin/probe`, and Ruby or Rails gave each value first.

| File | Asks | Found |
| --- | --- | --- |
| `plain_cases.rb` | a send by a computed name hands no value; a list or a hash that a call writes out; a def at the top; a parameter given back | `to_enum(way).each(odd)` hands `odd` to the method, written `::Integer` for `"x"` |
| `module_function_shop_cases.rb` | which defs `module_function` copies to the module | an alias that `module_function` names hands the module itself |
| `answers_shop_cases.rb` | which body answers `helper_method`, and whose `raise` a `class_methods` block calls (`SIDE=helpers` or `raises`) | a method that a callback's block puts on the object |
| `callback_singleton_shop_cases.rb` | the same with the controller's own method | the base is wrong too |
| `handed_class_cases.rb` | a gem without signatures that builds the app's class | the class handed on as `box.class`, or `Box.extend(Gem::Module)`; the base is wrong too, and in more forms |
| `replaced_shop_cases.rb` | `@x = first` and then `@x \|\|= new` | a `return` between the two lines leaves the nil; the base is wrong too |

An `Enumerator` appends the arguments of `each` to the ones it was made with, so an enumerator by a computed name has no known count of arguments.
Every other way of a send that hands on nothing was right or had no type.

Rows that print HOLE and are none: "right, a fold of nothing" (the expression gives a list), "right, given back" (`Value` stands for the argument's own type), and "right, two lines" (its value is a stand-in).

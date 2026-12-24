# Kernel's methods before `initialize` writes a variable

`initialize` calls `Integer(count)`, `puts "start"`, or `Pathname(root)` and
then writes `@n`. The rule says that no such call reads the object, so the type
of `@n` and of its reader has no nil. That holds under five conditions.

1. **The name runs Kernel's body.** The class has Kernel above it, nothing that
   stands ahead of Kernel answers the name, and nobody took the name away.
2. **The body hands self to nobody.** It gives self to no block and does not
   return it. A `proc` or a `lambda` holds self in its binding, so what happens to
   its value counts too.
3. **The arguments do not hold self**, in a list, a hash, a splat, or a local.
4. **No code that the body runs finds the object another way.** The body calls
   `to_s`, `to_int`, or `write` of other objects, or runs a file.
5. **The write is not skipped** by what the call raises or throws.

`plain_cases.rb` has 74 forms against them, each with the value that Ruby gives.
Conditions 2, 3, and 5 held in every form. Three forms give no answer in a plain
project, which loads no signatures of `delegate`, `openssl`, or `pp`. What got past
the others:

| Condition | Form | Way out |
|---|---|---|
| 1 | A class below `BasicObject` with a `method_missing` that reads: `puts` and `raise` go to it. | Ask whether the class has Kernel above it. One below `BasicObject`, or below a class the texts do not show, keeps the nil. |
| 1 | `include Random::Formatter` on main, or `Object.include(Random::Formatter)`: the module stands ahead of Kernel in every class, and its `rand` calls `bytes`. | A module that no text defines, mixed into Object, counts like one mixed into the class. |
| 4 | `ObjectSpace.each_object(A)` in a file that is required, in `to_int` of an argument, or in a method of another object. The last one is wrong without this rule too. | Where a text names `ObjectSpace`, no variable is settled by order. |

In a Rails 8.1 app with every class loaded, the only bodies on these names from
outside Ruby are `require` (Zeitwerk) and `URI` (the uri gem). Neither hands self on.

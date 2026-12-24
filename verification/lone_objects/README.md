# A changed list beside objects that hold no element

Cases for `bin/probe` against the rule that a def which changes a list keeps
its types where the other values it reads are no collection. `real.rb FILE`
prints the class that each case gives in Ruby.

- `signed_cases.rb`: each way to the same list through an object, once with the change and once without. The second is the control: a row whose control has no type tests nothing.
- `more_cases.rb`: `to_a`, `to_ary` and Enumerable given by an alias, a definer, a delegator, or a text, and a constant of the name of a class written in other ways.
- `splat_cases.rb`: `[*object]` where `to_a` comes from `define_method`, a delegator, or `method_missing`. The checker takes the object itself for the element, with no changed list in sight.

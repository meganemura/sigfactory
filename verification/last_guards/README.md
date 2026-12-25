# Guards that were added last

`forms.rb` holds 23 forms for the guards that closed the counterexamples of #965, #972, #978, and #982: objects and classes in a constant's list, the hash that reaches an attribute writer, a number of the request, `reload`, and a write in a controller. They run with `verification/constant_elements/shop_groups.rb`.

At 1c4ae4306 one was wrong: a variable written in a branch of `case` with `in`, which `verification/multiple_assignment/` holds as a cause of its own.
The attribute writers are untyped in this app even in the control, so their forms test nothing here.

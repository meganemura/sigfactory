# Variables whose writes wait for each other

`@copy = User.find(@user.id)` and `@user = @copy` read each other. The rule leaves a write out while the variable that it reads has no type, so the type of what comes in from outside can go round. A write that is left out for good would hide a class of value.

`random_cases.rb` puts classes together at random (`SEED`, `COUNT`): three variables that read each other by a copy, a condition, a method at one to three steps, a block, a list. Ruby runs each by many orders of calls, and each class of value that `@a` held is a case. Run with `bin/probe`. "no variable in the signatures" means untyped.

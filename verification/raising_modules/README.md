# A module's method that raises

A method of a module may end with `raise` where it has no value. That exit gives no value only where the `raise` is Kernel's for each object that runs the body. A `Thread` has a `raise` of its own, which gives nil on an ended thread, and any object can take a module in.

```sh
bundle exec bin/probe --checker scarp verification/raising_modules/shop_cases.rb   # ONLY="a module in a list" picks a form, NAMES=1 lists them
```

## Conditions

1. **A mixer that a text calls names each module it gives, or it may give any.** `include(*MODULES)`, `include mod` and `include Loud.itself` in a class body name none. This holds for `include` with no receiver as for the others: only a string or a number as its value shows a matcher of a test.
2. **A method that a text takes off an object may run on any other.** `define_method(:x, object.method(:held))` binds a method of a module to a class without the module, as `unbind` and `bind_call` do.
3. **Each holder of the module keeps Kernel's `raise` in the booted app.** Ask the class itself (`Holder.instance_method(:raise).owner`), since a `Struct` can get a member whose name the text computes.
4. **A superclass that an expression gives can be another one in another environment.** `class Taken < (Rails.env.test? ? Thread : Object)` boots as a child of Object in development.

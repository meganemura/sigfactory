# Instance variables that a block of a controller's callback writes

The rule at 8625ab993 counts `before_action { @page = page }` in the body of a controller, and the block of `rescue_from`, as a write on an instance. The files hold groups for `verification/constant_elements/shop_groups.rb`, which runs the callbacks and prints each value beside its type; the parent is c59ba04c2.

## What the rule needs

1. **The guards that ask defs alone.** `Reassigned.scan` looks for a local with two writes in a def only, and the block closes over the class body, or holds such a local itself. `start = 1; before_action { @a = start }; start = "s"` gives `Integer?` for a String, and so do a local that a loop of the class body writes and one that `[1].each { other = "s" }` writes inside the block. The blocks of tests (`setup { @a = start }`) are wrong in the same way at the parent.
2. **A collection that a block changes.** `before_action { @rows = [1] }` with `before_action { @rows << "s" }`, `@rows.push("s")`, or `@table["b"] = "s"` keeps `Array[Integer]?` or `Hash[String, Integer]?`. A change in a def widens it to `Array[untyped]?`, as it should.
3. **A handler run on another object.** `PagesController.rescue_with_handler(error, object: self)` runs the block of `rescue_from { @a = "s" }` on any object. The class that calls it has `@a: Integer` now, and none at the parent, where the write kept it untyped.
4. **Lines on right code.** `before_action { @customer = Customer.new }` with `def show = @customer.name` gets "`(Customer | nil)` does not have method `name`", in an action and in a later callback's block. The same code with `before_action :load` gets no line, since that write is known to come first. The parent has no line in either. Either the block of a callback with no condition counts as such a write, or the variable stays untyped where nil is there only because the write was not shown to come first.

## What holds

- A write in the `included` block of a concern, by a macro of the app's own, from an initializer, and by `on_load` keeps the variable untyped, and so does a `before_action` of the app's own, or a changed `_insert_callbacks`.
- The class above and the class below join their types.
- `next` in a block, a local set through a binding, the block parameters, `self`, and a variable of the class with the same name give no wrong type.
- A mailer's callbacks and a job's `rescue_from`.

## Wrong before the rule too

`before_action :copy; before_action :load` with a public `copy` that sets `@copied = @customer`: the type of `@copied` has no nil, though `copy` runs before `load`. With a private `copy` the nil is there.

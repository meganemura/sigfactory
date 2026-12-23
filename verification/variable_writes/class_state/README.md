# The variables of a class's own object, and modules with attribute writers

`bin/probe` runs `plain/` on its own and `shop/` in a booted copy of the shop.

At commit a13208b03312053d0a89b90e301bf711ef8be3e2 with scarp:

- A list that a class keeps and that grows is wrong (A16, A17, L3, L4): `def self.v = @x ||= [1]` with `def self.add(w) = @x << w`. The same def for an object's variable has no type (L1, L2).
- A variable that Rails writes on the class too is wrong: `@content_columns` on a model holds an Array once `CsOrder2.content_columns` has run, and `@controller_name` on a controller a String once `CsController.controller_name` has. The case with `@quoted_table_name` prints HOLE, but Rails 8.1.4.1 does not write that name on the model, so it does not count.
- A write in a template, `<% CsErb.instance_exec { @cse = "s" } %>`, is not seen. The same write in a Rake file, an initializer, and a test is.
- A def on one object, `def BOX.keep = @x = "s"`, is wrong (B10, K2, K3). K2 and K3 are wrong at commit 6a6712a0 too.
- C4 prints HOLE because the run-time expression itself extends the object, which no text of the project does. The same line in a text takes the type away.
- Every other form is right or has no type.

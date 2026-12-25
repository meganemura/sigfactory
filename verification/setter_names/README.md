# The end of a name that a send puts together

`row.send(name + "=", value)` calls a method whose name ends in `=`, so a method with another name keeps the type of its parameter.

- `cases.rb` holds 30 ways to run such a method by a setter's name all the same: an alias, `define_method` with `instance_method`, a delegate, `method_missing`. In a plain project the control has no type, so it only gives `shop.rb` its forms.
- `shop.rb CHECKOUT [NAME...]` runs them in a booted copy of the shop. Always name `right` too. `define_method` and `method_missing` hold the control, so they run apart.

At 3ac1327b2 each has no type, for a reason of its own.

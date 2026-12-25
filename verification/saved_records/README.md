# What may follow a save

After `if @order.save`, the checker reads `@order` as a record of the table, so `@order.created_at` is no nil. These forms put a nil or another record in between, for `verification/constant_elements/shop_groups.rb`. The line should stay wherever Ruby raises.

At ffdf3333a it stays for a second write by a target, by a method of self, and by a block that calls one. It is lost where a column is set to nil by its name (`@order[:created_at] = nil`), as it is for a local on main.
`self.order = Order.new` through `attr_accessor` is not counted as a write of `@order`; in this app such a variable has no type, so nothing shows.

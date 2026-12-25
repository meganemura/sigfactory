# What a helper asks of the views it runs in

The interface that a helper's signature asks of the views names each method of `helper_method`, with the parameters that the views take. Where a view takes other arguments than the interface says, `check` would refuse a right call.

`forms.rb`: 12 small shops. `ZtopController` hands `zq` to its views, and a controller below gives `zq` an argument in another way: a def, `helper_method` again, `define_method`, a module mixed in ahead, a keyword, a block, an alias, a helper module that answers first, and a method put on the view's class. Run them with `../constant_elements/shop_groups.rb`.

At 72664fcac no right call is refused, and the one wrong call (`zq(true)` where every view takes none) is.

# Forms against the type of `select` with the primary key first

`ruby forms.rb DIR` writes one shop a form for `bin/probe`. Every case states a bare Object, so compare the type with what `SHOP=<a copy of the shop with its database> ruby ../passed_arguments/real.rb DIR/NAME_shop_cases.rb` prints. `uses.rb` is a model with 30 right uses, all of which run: `sigfactory check` should refuse none that it does not refuse without the rule.

At commit d35adbd4efa5397bbecce6c14060ca0f74a837f6 with scarp, 78 forms:

- Wrong through this rule: `select_values`, `select_values_local`, `values_push`, `values_concat`, `values_replace`, `values_sent`, `values_block`. `relation.select_values` gives the relation's own Array, and code changes it in place with no `select_values=`. A relation of `where` alone gives a frozen one, so only a typed `select` reaches this.
- Wrong with `where` in place of `select` too: `projections`, `projections_shift` (as `where_projections`), and `front_select`, `front_select_open` (as `front_where`), where an initializer puts a method of its own in front of a relation's.
- Every other form is untyped, raises, or has a type that holds the value.

`uses.rb` gains one line, a customer that may be nil, which any relation of orders gives. `gift_wrap` is refused without the rule too.

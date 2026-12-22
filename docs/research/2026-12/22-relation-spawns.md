# 22: Does a query method keep the class of its relation?

## Question

`Order.where(paid: true).limit(10).to_a` loses its type at `limit`. Which class does each query method give, for every application?

**Hypothesis.** A query method copies its receiver, so it gives a relation of the receiver's class, whatever its arguments are.

**Experiment.** The bodies of 15 query methods, `load`, `reload`, `all`, and `unscoped` were read in Active Record 8.1.4.1 and 8.2.0.alpha, with `spawn` and the scope of an association. A conformance ran them on a relation, an association relation, two collections, and the model's class, with no scope open and inside the scoping of either class. A Lean model proves that a chain keeps the class.

**Result.** The hypothesis holds for a relation and for an association relation. On Lobsters, typed slots rose from 428 to 441 with none lost, and typed calls from 6,768 to 6,794. Writebook rose from 178 to 179. Campfire did not change.

**Counterexample.** On the model's own object the class is not fixed. Inside `customer.orders.scoping { ... }`, `Order.limit(1)` is an association relation. The type names both classes there.

**What it showed.** With more receivers typed, `sigfactory check` on Lobsters reports four more lines. Two are false: `eager_load` refused a hash between two names, and `typed_store` makes a `?` method that the facts did not hold. Both are gaps that `untyped` had hidden.

**Decision and next test.** The types are on by default. The two gaps get a fix of their own.

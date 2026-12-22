# 22: Which reads of a relation have one type?

## Question

App code asks a relation for its records, its count, and whether it holds any. Can `to_a`, `count`, `size`, `length`, `empty?`, `any?`, `none?`, `one?`, and `many?` have one type on every model, with no RBS collection?

**Hypothesis.** Yes, on a relation that nothing groups. A grouped relation gives a Hash from `count` and `size`.

**Experiment.** The bodies from each read down to the query and to the cast of the count were read in Active Record 8.1.4.1 and 8.2.0.alpha. A conformance ran each read on relations, collections, and the model's class, loaded and not, on rows and on none. A Lean model takes a relation as its rows with an optional group. Probes then tried the ways a group can reach a relation whose type names none.

**Result.** The hypothesis holds for a relation that no group reaches. On Lobsters, typed slots rose from 417 to 428 with none lost, and typed calls from 6,739 to 6,768. Campfire and Writebook gained no slot.

**Counterexample.** Four forms put a group on a relation without a word in its type: `group!`, `scoping`, a class method that a grouped relation calls (`Order.group(:status).total`, where `total` calls `count`), and `merge!` of a grouped relation. In an app with such a call, `count` and `size` stay `untyped`. A first check refused every `merge!` and lost 7 of the 11 slots. The check now reads what `merge!` is given.

**What is still open.** A module that `extending` puts on a relation can replace a read inside a class method. The finders have the same gap.

**Decision and next test.** The types are on by default. The query methods that keep a relation a relation (`limit`, `having`, `unscope`) come next, since a chain loses its type at the first one that has none.

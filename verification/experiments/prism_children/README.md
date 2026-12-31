# Which children does a recursive predicate visit?

A predicate that calls `node.compact_child_nodes.all?` can stop on the
first falsey answer. Keeping just the set of children would lose both
order and repeated visits. This experiment compares the complete ordered
sequence before the predicate runs.

From the repository root, with the bundle and Lean toolchain installed, run

```sh
(cd verification/lean && lean ../experiments/prism_children/Children.lean)
bundle exec ruby verification/experiments/prism_children/measure.rb
```

* Lean proves that appending children in field order gives the same list
  as flattening all child slots and dropping absent ones. The proof allows
  repeated children, empty lists and any initial accumulator.
* Ruby predicts a literal array or a fresh array with append operations
  from each loaded direct node subclass's field declarations. It checks
  the method body against that prediction. A spelling change can require
  review even when the result stays the same.
* For the repository's library files, Ruby walks the unfiltered child
  lists and checks class, length and object identity at each position
  against the compact list. The output separates classes exercised by
  these files from classes whose source was checked.

The source comparison assumes the installed Ruby sources describe the
loaded methods. The model assumes ordinary field readers, node lists,
truthy present children and standard array operations. It does not verify
the parser, arbitrary subclasses, modified methods, refinements or changes
to a tree during traversal. The runtime comparison shares the parser with
both readers. Neither check establishes a return type for a block that
can exit its enclosing call.

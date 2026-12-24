# A model as a Hash

`order.as_json` and `order.serializable_hash` give a `Hash`.

## What the gem ships

Active Model makes the Hash from the names of the attributes. Active Record's `serializable_hash` changes the options and gives what `super` gives. `as_json` asks `serializable_hash`, and `Hash#as_json` makes a new Hash from it, which a root puts into one more.

The keys are Strings when the Hash is made, and the type says `Hash[untyped, untyped]` all the same: an `as_json` of an application often adds Symbols (`super.merge(size: 1)`, `hash[:size] = 1`), which a type with String keys would refuse. The values are what the attributes, methods, and associations give, so they stay untyped.

## What takes the types away

- Each `serializable_hash` stands on the ones behind it. A definition of another gem that answers ahead of one of them takes its type, and every one that hands on what it gives falls with it, `as_json` too. Devise's `serializable_hash` is such a one: nobody has read it for this contract yet, so an application with Devise on a model has no type here.
- A text of the application that puts another `serializable_attributes`, `index_with`, or `Hash#as_json` in place, or that gives `serializable_hash` another body on one of these modules.

A model that writes `as_json` or `serializable_hash` itself has its own def in its own signature, which hides the module's.

## What Lean proves

`SerializedHashes.lean` models a chain of defs, each of which makes a Hash, hands on what the next one gives, or raises.

- `a_chain_gives_a_hash` and `as_json_gives_a_hash`: however long the chain is, it gives a Hash or raises.
- `a_strange_def_breaks_it`: one def that nobody read, anywhere in the chain, may give another value.

# Safe instances

What `new` gives on a class of concurrent-ruby, as in `@pool = Concurrent::FixedThreadPool.new(1)`.

## What the gem ships

- `Concurrent::Synchronization::SafeInitialization#new` gets `(*untyped args) ?{ (untyped) -> untyped } -> instance`.

A class that calls `safe_initialization!`, or inherits from one that does, extends this module, so its `new` is this def and not Ruby's own.
The arguments stay untyped, since the def takes any and hands them on.

## What it stands on

- One body: `new` is `super(*args, &block)` with an `ensure` that calls `full_memory_barrier`. An `ensure` gives no value.
- `safe_instances_conformance.rb` runs on the archives and calls `new` on classes of its own.

## What Lean proves

- `own_class`: the object is of the class that `new` was called on.
- `ends_do_not_count`: what `initialize` and the wait return has no part in it.
- `agrees_sound`: the checker that `certify` asks about one run holds the three answers.

## What it assumes

- No class that extends the module inherits a `new` of someone's own, behind this one, that gives an object of another class. A `new` ahead of it takes the type away.

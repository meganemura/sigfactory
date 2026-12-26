# Registry lists

What `YARD::Registry.all` gives, as in `@objects = YARD::Registry.all`.

## What the gem ships

- `YARD::Registry.all` gets `(*untyped types) -> ::Array[untyped]`.

The elements stay untyped. A list by type looks each path up again, and the lookup gives nil for a path that is gone.

## What it stands on

- `all` selects from the values of the store, or adds a list for each type to an empty one, and both ends are an Array.
- `thread_local_store` gives the store of the thread, and `clear` puts a new `RegistryStore` there.
- `RegistryStore#values` is `Hash#values`, and `values_for_type` ends in a `map`.
- `registry_lists_conformance.rb` runs on the archives and asks a registry with a class and a method.

## What Lean proves

- `one_type`: a question for one type gives the objects of that type.
- `nothing_held`: an empty registry gives an empty list whatever is asked.
- `agrees_sound`: the checker that `certify` asks about one run holds each answer to the model.

## What it assumes

- Nothing but YARD keeps an object under the thread's `:__yard_registry__`, and a `.yardoc` folder that YARD loads was written by YARD.

# What does a method of an application give that ends in the `super` of a library?

## What is unsure

An application overrides a method of a library and ends in `super`. Its result is what the library's method gives, and four such methods of the target applications have no type for that:

- `begin_transport` of `Net::HTTP`. Its source shows a String, from `req["host"] ||= addr_port()`. The source belongs to Ruby itself, and a contract holds an application to the bodies of the gems in its lock.
- `caches_page` of `actionpack-page_caching`. It gives nil where no cache is on, and else what `after_action` of Action Pack gives, an Array. So a contract would stand on two gems, and it can read its member only where the lock of the test application holds both or neither.
- `keep_node?` of `Rails::HTML::PermitScrubber`. It gives what `include?` gives on a list that the application chose, and `tags=` takes any Enumerable, whose `include?` can be the application's own.
- `scrub_attributes` of the same class. It changes the node and ends in one of several calls: a String, nil, or a list. Loofah drops the value.

## What the code does now

All four stay `untyped`, with the reason that `super` is untyped. `scrub` and `scrub_attribute?` of the scrubber, `add_data` of `svg-graph`, and `combined_fragment_cache_key` of Action Pack have types.

## Size

One result each: Campfire 1, Lobsters 1, Writebook 2. The two of Writebook have another branch that is untyped too, so a type of the library's method alone would not type them.

## What would settle it

- Contracts that hold an application to the bodies of the Ruby it runs on, by the digest of the def, as they hold it to a gem's.
- A builder that reads one contract's member from the archives of the reviewed versions, whichever gems the test application holds.
- A reading of every `tags =` of the application's files that shows each value to be an Array or a Set.

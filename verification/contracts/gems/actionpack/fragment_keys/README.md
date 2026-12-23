# Fragment keys

`combined_fragment_cache_key(key)` gives an Array. The elements stay untyped.

## What it stands on

`AbstractController::Caching::Fragments#combined_fragment_cache_key` builds an Array of four parts, changes that Array in place with `flatten!(1)` and `compact!`, and gives it back. Neither call can put another object in its place, and the results of the two calls, which can be nil, are not used.

## Why it is right

`FragmentKeys.lean` models the body for every key. `it_begins_with_views` says that the key holds `:views` whatever else it holds, and `a_nil_key_adds_nothing` that a nil key does not make the result nil.

An application often gives the method a body of its own that ends in `super`. The type is what that `super` gives.

## Where the type is not written

Where a module of the application defines the method and a controller includes that module, the module answers ahead of Action Pack's, and the type is left out for the whole application. A definition in a controller class does not do that.

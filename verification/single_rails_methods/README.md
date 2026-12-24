# Types of single Rails methods, HTML helpers, and digests

Attacked on 4a99ac895 with scarp, in 46 booted copies of the shop, one form each beside the right ones.
`ruby_values.rb` prints what Rails 8.1 gives where something else answers, and `shop_cases.rb` holds the forms that got a wrong type (`ONLY=hash_below`, `hash_made`, `empty_tracker`).

## Wrong

| Form | Written | Ruby gives |
| --- | --- | --- |
| A subclass of `HashWithIndifferentAccess` with an `include?` of its own, given to `Parameters.new` | `bool` for `key?`, `has_key?`, `member?`, and, where the subclass is found by its text, `include?` | what that `include?` gives |
| `ActiveModel::NullMutationTracker.instance.define_singleton_method(:changes) { 5 }` | `Hash` for `saved_changes` and `previous_changes` | 5 |

- `Parameters` hands `include?` to its hash, and `key?`, `has_key?`, and `member?` are second names of that method. So the body that answers is `include?` of the hash, and the contract asks about `Hash#key?`.
- The three readers of changes end in `changes` of a tracker, and only the trackers' readers stand among the calls that no other code may answer.

Neither is likely in an app. Both are a line in the contract.

## Right

- `sanitize` with a sanitizer whose value has an `html_safe` from Struct, Data, OpenStruct, `method_missing`, or a delegate, `capture` with a String or an output buffer of a class of the app, and a write of the raw buffer by name.
- An element that HTML does not name, where Object or the builder gets a method of the name by `attr_accessor`, `delegate`, `alias_method`, a refinement, a singleton def, or `extend`.
- `changes` and its kin with a store accessor, a concern, a delegate, a subclass, `extend`, and a singleton def.
- File names with a subclass of the blob or of the name, a def written later, and paths with a def on the route set.

A name put together while the app runs (`%w[price list].join("_")`) stays a premise of every library type.

## Right uses

`right_uses.rb` has 214 lines that Ruby runs, but for two that raise there (`given(**params.permit(:a, :b).to_h)` and the `url_for` of a route the app has not).
Steep and scarp refuse the same two calls: `tag.price_list(*["a"], **{ id: 1 })`, which is right and which nobody writes so, and `secure_compare(ENV["PATH"], "b")`, which raises where the variable is not set.
`{}` given to `each_with_object` or `inject` on one of the new hashes is a warning now, as it is on every typed list.

## Types that are lost

- `found || reject_unauthorized_connection` stays untyped though the method is `bot`: a body takes a `bot` as "never returns" from `raise` and `fail` alone (`Project::RAISING`).
- `photo.attach(io: io, filename: "a.png")` or `ActiveStorage::Blob.new(filename: "a.png")` anywhere takes the type of `Blob#filename` away, as a value given to one object. Nearly every app that stores files writes one.

# Kept values

`presence`, `presence_in`, and `in?`: `title.presence || "-"`, `role.presence_in(ROLES)`, `host.in?(HOSTS)`.

## What it writes

- `Object#presence` and `Object#presence_in` give `self?`: the value itself, or nil.
- `Object#in?` gives `bool` for an Array, a Range, a Hash, a Set, or a String. For anything else it stays `untyped`, since a class of the app may answer `include?` with any value.

## What it stands on

- The bodies of the three methods, in `lib/active_support/core_ext/object/blank.rb` and `inclusion.rb`, by a marker in each.
- `kept_values_conformance.rb` runs on the bundle's own Active Support. It notes whether each value came back as the same object, and what `in?` gave for a member and for another value.
- The contract writes nothing when the conformance did not run, and stops the run when it saw other values than the signatures say.

## Why it is right

`presence` is `self if present?`, and `presence_in` is `in?(other) ? self : nil`. Both only test the answer they get, so what they give is the value or nil, whatever `present?` or `include?` answers.

## What Lean proves

`KeptValues.lean` models the three bodies.

- `presence_keeps` and `presence_in_keeps`: for every test, the value comes back, or nothing.
- `inside_is_theirs`: `in?` gives what `include?` or `cover?` of the other object gives, so its answer is a truth value where theirs is.
- `agrees_sound`: the checker that `certify` asks about one run holds what each call gave, and the written returns.

## What it assumes

- No file of the application defines these methods again on a class whose value it asks. The gem checks this where it ships the types.
- A gem's class below Array, Range, Hash, Set, or String answers `include?` with true or false.

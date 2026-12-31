# Should `Current.user` have a type while nothing shows that it is not nil?

## What is unsure

An attribute of `ActiveSupport::CurrentAttributes` starts as nil and holds what the last write stored, so the true type of its reader is the class of every value written, or nil.

```ruby
class BooksController < ApplicationController
  before_action :require_authentication

  def index = Current.user.books
end
```

With `User | nil` as the type of `Current.user`, the checker refuses `books` here, though the callback has stopped every request with no user.
The goals ask for both: as few `untyped` places as possible, and no false finding.

## What the code does now

In the signature files the readers are `untyped`, and so are the writers that Active Support generates.

While sigfactory infers types, a reader has the class of what the code writes, or nil (`lib/sigfactory/current_attributes.rb`).
So `Current.user.books` has the type of `books`, and so does a method that returns it: the line raises where the user is nil, so what follows it holds without one.
A value that is `Current.user` itself, such as `def viewer = Current.user`, stays `untyped`, and `sigfactory untyped` lists it.
The reader has no type either where something may write the attribute that no call shows: a default, the attributes by a key, a value that the checker does not know, or code that takes the class or its one object for anything but reading and writing an attribute.

## Size

The readers of `user` and `session` were given their true types by hand on two of the target applications, with types from bodies on, on 2026-12-23.

| Application | Results that gain a type | Other places | Findings of `sigfactory check` without the untyped receivers |
|---|---|---|---|
| Writebook | 7, 6 of them methods of `Current` | 0 | 31 to 50 |
| Campfire | 12, 6 of them methods of `Current` | 5 instance variables, 1 parameter | 74 to 138 |

Nearly every new finding is a call on `Current.user` that a callback guards.
CodeTriage and Lobsters do not use the class.
In Campfire the type cannot be inferred today in any case: the session comes back from a cache as a record whose class is read from a string.

## What would settle it

A rule that says where a callback has made sure of the value, as `lib/sigfactory/guards.rb` does for the reader of a library: here the callback calls a method that writes the attribute or ends the request.
With such a rule on both applications at no more findings than now, the readers can take the type of their writes.

`verification/current_attributes/CurrentGuard.lean` formalizes this condition (`guarded_action_is_non_nil`): when every non-halting path through a `before_action` chain writes a non-nil value and no subsequent step before a read overwrites or resets the attribute, the read is guaranteed non-nil; `overwrite_breaks_guard` gives the counterexample when a later step resets or overwrites it.
In the two target applications that use `CurrentAttributes`, 87 of 89 controller reads occur inside action `def`s while writes occur in only 3 places per application, so check-time narrowing of `Current.<attr>` inside guarded actions covers nearly all controller reads without changing the `T | nil` signature.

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

The readers are `untyped`, and so are the writers that Active Support generates (`lib/sigfactory/signatures.rb`).
A trial that typed the readers from their writes was taken out again, because it had no way to say where the value is not nil.
It also missed three ways to write: a file that the check does not read, such as a test, `Current.set` and `Current.with` with the value under a key, and a writer of the app's own that hands its argument to `super`.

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

# May `find_signed!` give a record, though it gives nil for the signed id of a record read without its id?

## What is unsure

`find_signed!` finds the record of the id a text holds, and raises where the text or the row does not hold.
It does nothing where that id is nil:

```ruby
partial = Customer.select(:name).first
text = partial.signed_id        # the id was not read, so nil is signed
Customer.find_signed!(text)     # nil
```

A list of ids that code signs with the verifier by hand gives a list of records.
Nobody who calls `find_signed!` expects either, and `Customer?` would report a nil at each use of the record.

## What the code does now

`find_signed!` stays untyped: it has no entry in `Registry` (`lib/sigfactory/registry.rb`) and no contract.
`find_signed` gives a record or nil, which holds here too.

## Size

One method in the target applications: Campfire's `User.from_avatar_token`.

## What would settle it

A reading of the app that shows that every call of `signed_id` is on a record read with its id, and that no text names the verifier.
Or a decision that a nil that only such a record gives is left to the reader, as a named premise.

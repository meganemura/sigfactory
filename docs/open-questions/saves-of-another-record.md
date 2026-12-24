# Should `check` report a read that a save of another record may have changed?

## What is unsure

A callback of one record may clear an association of another one, between the test of that association and its next read.

```ruby
Coupon.before_save { order.customer = nil }

return unless order.customer
coupon.save
order.customer.name # raises where the callback ran
```

The goals ask that each line `check` prints is a real fault, and that a real fault does not pass without a word.
Any call may run code that reaches any record, so a report of every such read would mostly name code that is right.

## What the code does now

`sigfactory check` reports nothing here.
`ChangedReads` names a read only where it finds a write of the reader in code that the def runs on the same record, or hands that record to.

No type stands on the test: the second `order.customer` still has the type `Customer | nil`.
`test/probes/changed-elsewhere/` holds six forms of it.

## Size

Counted on 2026-12-24, with types from bodies and interfaces on: CodeTriage at 6e1ff9bae, Lobsters at de4b0d1aa, Writebook and Campfire at ff52d98e2.
For the count, `save`, `update`, `create`, `destroy`, `touch`, and the methods like them were changes of every record.

| Application | Lines this adds |
|---|---|
| Lobsters | 0 |
| CodeTriage | 0 |
| Writebook | 0 |
| Campfire | 0 |

## What would settle it

An application where a save stands between such a test and its read, and a callback of the saved record writes the reader.
A rule would then have to find that write in the callback, and to say nothing where a `break` or a `return` keeps the save from reaching the read.

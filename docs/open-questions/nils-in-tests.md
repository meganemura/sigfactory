# Should the check report a call that may be on nil in a test?

## What is unsure

```ruby
order = customer.orders.first
assert_equal 3, order.line_items.size
```

`first` may give nil, so the refusal is true of the types.
[The goals](../goals.md) ask that every printed line be a real fault or a real gap in what the application states.
In a test the lines above make the record, and where they do not, the call raises and the test fails, so the line tells its reader nothing that a run of the test does not.
But a test that nobody runs, or a branch of a helper that no test reaches, can hold a real one.

## What the code does now

With `Sigfactory.check_tests = true`, such a call is not reported in `test/` and `spec/`: `Sigfactory::TestNils` and `CLI#without_ruled_nils`.
The call must be right for the value that is no nil, so a misspelled method stays reported.
So do a nil given as an argument, which may be taken without a word, code outside the tests, and the previews of mails, which a person runs by hand.
A call on what `URI.parse` gives is read the same way: only a web address has a `request_uri`, and a test that parses another one raises there.

What is left out stays visible: `sigfactory check` ends with one line that counts these calls, and `sigfactory assumed` lists each one with its place.
The count changes neither the exit status nor the baseline.

## A local that a block of the test writes

```ruby
order = nil
assert_difference -> { Order.count } do
  order = customer.orders.create!(total: 3)
end
order.reload
```

The checker keeps nil alone behind the block, so the last line is refused, and it is right.
Three forms of a rule that reads the block's value there were tried and withdrawn, since each lost findings that are true:

- A note on the local with the types of all its writes, for every block outside a def. It lost each misspelled call on a list that the test fills, as in `names << "second"; names.first.upcsae`, and the reads in front of the block.
- The same for the reads behind the block alone. It took a def, a lambda, or a class of its own for a block, and a second `order = nil` for none.
- One shape alone: `order = nil`, one block that writes it, and a read behind that block. The type of the block's value came from the text as it is, and there `Order.first.customer` has none, since `first` may give nil. So `customer.nmae` behind the block was let pass.

What would settle it is a checker that joins what a block writes with the value in front of it.
A rule here would have to take the type of the write from the text in which the nils in front of it are ruled out, and leave the local alone where that text gives none.

## What was not tried

A row that the test makes and reads back with a query, as `customer.orders.first` after a create, or from the fixtures, could be shown to be there.
That needs what the query selects and what the lines between delete.
It was not tried, and nobody measured how many of the lines it would settle.

## Size

Of the 256 lines of this kind at that time, 255 ran in the passing suites of the three applications, so none of those is a fault today.

Main at `d2556072e` with the fixes of false findings that came with this one, everything on, scarp 0.3.4:
247 lines on CodeTriage, Lobsters, and Writebook.
By the graded places of the ledger, none of them is real, 4 are false, and 243 are unsure, because a reader has to follow the fixtures to decide.
The 12 real ones in `test/` are all in previews of mails.

## What would settle it

Real faults of this kind in a test that its suite does not show, in more than a few of the 243, would bring the lines back.

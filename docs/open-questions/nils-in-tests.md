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

With `Sigfactory.check_tests = true`, such a call is not reported in `test/` and `spec/`: `Sigfactory::TestNils` and `CLI#without_test_nils`.
The call must be right for the value that is no nil, so a misspelled method stays reported.
So do a nil given as an argument, which may be taken without a word, code outside the tests, and the previews of mails, which a person runs by hand.
A call on what `URI.parse` gives is read the same way: only a web address has a `request_uri`, and a test that parses another one raises there.

## Size

Main at `d2556072e` with the fixes of false findings that came with this one, everything on, scarp 0.3.4:
247 lines on CodeTriage, Lobsters, and Writebook.
By the graded places of the ledger, none of them is real, 4 are false, and 243 are unsure, because a reader has to follow the fixtures to decide.
The 12 real ones in `test/` are all in previews of mails.

## What would settle it

Real faults of this kind in a test that its suite does not show, in more than a few of the 243, would bring the lines back.

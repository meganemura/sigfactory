# May a check read an enum on a column with no nil as one of its values?

## What is unsure

`status` is an enum on a column that holds no nil:

```ruby
Order.placed.map { |order| order.status.humanize }
```

`sigfactory check` refuses `humanize`, since the reader may give nil.
In most code the row holds a value of the enum, and the finding is false.
But the reader does give nil in two cases:

- The row holds a value that the enum does not name, as `update_all(status: "lost")` leaves it.
- Code assigns a blank, as a form does. After `order.update(status: "")` returns false, `order.status` is nil, and an edit page that is rendered again with `order.status.humanize` raises.

A plain column has the second case too. After `line.update(unit_price: "")`, `line.unit_price` is nil, and the check says nothing of it.

## What the code does now

The type of the reader has the nil (`Signatures.reads_nil?`), and the check reports it at each call, for an enum and not for a plain column.
A trial read each such enum as one of its values, and named that as a premise in `sigfactory assumed`.
It was taken back, since the check then says nothing of the edit page above, which it reports today.

## Size

Not measured.

## What would settle it

One of these:

- A decision that an enum is read as every other column with no nil is, with the blank named in the premise.
- A rule that finds each enum that no text of the app gives a value it does not spell: no `permit` or `expect` with its name, no `permit!`, no bulk write of data with unknown keys, and no writer with a value that is not one of the enum's. The false finding would then stay in apps with a form for the enum.

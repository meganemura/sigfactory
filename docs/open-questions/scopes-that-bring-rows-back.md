# When does a scope bring back rows that the query in front of it left out?

## What is unsure

`sent` leaves out the orders with no `placed_at`, and `with_drafts` brings them back:

```ruby
scope :sent, -> { where.not(placed_at: nil) }
scope :with_drafts, -> { self.or(Order.where(placed_at: nil)) }

Order.sent.with_drafts.map { |order| order.placed_at.to_date } # raises for a draft
```

`sigfactory check` says nothing there.

## What the code does now

`FilteredReaders.questions` reads each scope of the chain as a query that keeps to the rows in front of it, whatever its body calls.
So the condition of `sent` counts behind `with_drafts` too.
A call that stands in the chain itself, and not in a scope, ends the search unless it is on the list `KEEPS`.

A repair was tried three times and taken back.
Each time it refused right code that the check accepts today:

- A list of the calls that keep the rows left out `where.missing(:coupon)`, `left_outer_joins(:line_items)`, `group(:customer_id)`, `joins(:customer).merge(Customer.named)`, and the scopes that Rails makes for an enum (`paid`, `not_paid`).
- A list of the calls that bring rows back read `unscope(where: :status)` as one that drops every condition, and `rewhere(placed_at: Time.current.all_week)` as one that may let a nil in.

These bodies do give a nil, each behind `sent`:

- `self.or(Order.where(placed_at: nil))`. With `or(where(placed_at: nil))` there is none, since Rails runs that `where` on the scope's own rows.
- `unscope(where: :placed_at)`, `unscope(:where)`
- `merge(Order.where(placed_at: nil))`, also through another scope, or with the column under an alias, the name of an association, or `"orders.placed_at"`
- `rewhere(placed_at: nil)`
- `Order.order(:id)`, a query that starts at the model

## Size

Not measured.
A scope that brings rows back, behind one that asks for the same column, is rare.

## What would settle it

A reader that says, for each column, which condition stands after the whole chain, as Active Record does itself: `where` adds one, `rewhere` and `merge` put one in the place of another, and `unscope` takes the named ones away.

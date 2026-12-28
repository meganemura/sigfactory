# When does a sum over an integer column of an association return an Integer?

## What is unsure

The column and the association can stay the same while the result changes.
In Business Shop, `Order#item_count` calls `invoice_lines.sum(:quantity)`.
With two saved lines it can give either of these results on PostgreSQL.

```ruby
Order.find(id).item_count # => 90003
InvoiceLine.group(:unit_price_cents).scoping(all_queries: true) do
  Order.find(id).item_count # => {350 => 3, 120000 => 90000}
end
```

Even a method with no call to `group` can change the scope in place.

```ruby
def report_by(options)
  lines = invoice_lines
  lines.scope.merge!(options)
  lines.sum(:quantity)
end
```

For the same order, `report_by({})` returns 90003.
With `group: :unit_price_cents` it returns the hash above.
An Integer result would make the checker reject a valid call to `keys`.

## What the code does now

The column form of `sum` in `Registry` returns `untyped`.
The block form can still give `Order#subtotal_cents` an Integer result.

## Size

At f1dfa345, Business Shop has 39 typed places out of 56.
The column sum keeps one result untyped, `Order#item_count`.

## What would settle it

A contract for the calculation that checks the column's result type and
rules out grouping on the receiver at the call, including scopes inherited
from a caller and changes through aliases. Both examples above must still work.

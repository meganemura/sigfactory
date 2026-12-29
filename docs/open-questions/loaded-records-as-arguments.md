# Loaded records handed to a method

Once some text of an app calls `order.line_items.build`, a line item of that association may have no row, and its columns may be nil.
`sigfactory check` reads the association itself as a query loaded it, so `order.line_items.map { |line| line.unit_price.cents }` has no finding.
The same line behind a method of the app has one:

```ruby
order.line_items.map { |line| line_json(line) }

def line_json(line) = { price: line.unit_price.cents }
```

## What the code does now

The parameter takes the type of the record with no row, and `check` reports `unit_price` as nil on a record from `LineItem.new`.
The type is right. The finding is false where no caller hands a new record on.

## Why it is not repaired

A repair that drops the finding needs to know that no way into the method hands on a record with no row.
Each of these did, while a repair called the parameter loaded:

- `show(line.dup)` and `show(line.order.line_items.new)` in a method that has `line` as its own parameter.
- A Rake task or a test that `check` says nothing of, and a job that Rails runs by its class (`RestockJob.perform_now(LineItem.new)`).
- `Seal.seal_line(LineItem.new)`, where a def in `class << self` hands on to the object's method of the same name.
- `Current.priced(LineItem.new)`, a class method called on a relation, and a def under `module_function`, where the checker names another method for the call.
- `printers.map { |printer| printer.label(LineItem.new) }`, where the receiver has no type.
- `before_validation { Checked.price(self) }` in the model. The checker gives `self` the type of a loaded record, and a callback runs before the row is there.

## What would settle it

- Ask every call of the method's name in the app, on any receiver, as the only list of callers. This closed all but the last form, and costs the methods whose name another class has too.
- Take a value for loaded only where its text shows a query or an association that gave it. `self`, and a call on `self` in a model, show neither, whatever type the checker gives them.
- Tell a one-line block or def of a model apart from one that runs before the row is written, as `Unsaved` does for a longer one. `before_validation { unit_price.cents }` has no finding today.

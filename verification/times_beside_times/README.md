# A time beside a time of another class, and what a column takes

The rule leaves out the refusal of `Time.now - Time.current` and `Time.now < Time.current`, and lets a date column take a Time, a zoned time column a Date, a decimal column a Float, and a float column a BigDecimal.

Both files are groups for `verification/constant_elements/shop_groups.rb`. The app needs one more table in `db/schema.rb`, loaded into its database:

```ruby
create_table "zthings", force: :cascade do |t|
  t.date "day"
  t.datetime "at"
  t.time "clock"
  t.decimal "cost", precision: 10, scale: 2
  t.decimal "whole", precision: 10, scale: 0
  t.decimal "wide"
  t.float "ratio"
end
```

`columns.rb`: seven times and ten numbers (NaN, the infinities, and very large and very small ones among them), each written to eleven columns and attributes in nine ways, with the class the reader gives after. `uses.rb`: 17 right and 27 wrong uses of times and lengths, 24 of columns, and 24 defs that hand a value on to a writer.

At 2d453aae4, of 684 rows of `columns.rb` two of a call that check accepts are wrong: `update_columns(at: Date.today)` casts nothing there, so the reader gives the Date until a reload, and its type says a TimeWithZone. Before, check refused the call. `update_column(:at, Date.today)` gives the same and was never refused. Every wrong use of `uses.rb` that raises for its times is still reported; where the difference of two times is itself used wrongly, as in `(Time.now - Time.current).no_such`, nothing is, since that difference is untyped.

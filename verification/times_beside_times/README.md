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

At 788cf7e72 check refuses the Date of `update_columns` again, and no row of a call that it accepts is wrong but `update_column(:at, Date.today)`, as before the rule. `uses.rb` reports the same wrong uses, one right use fewer is refused (`BigDecimal("1") <= 1.day`), and each value that a def hands on fits its type. The refusal of `update_columns(at: DateTime.now)`, which runs, names a Date as what the column takes.

`casts.rb`: a length of time given to a library's number of the same name as a column, in 12 shops of 28 readers each. It needs a table `zslots` with `uid` (string), `gid` (integer), `open_timeout` (float), `read_timeout` (decimal), `write_timeout` (boolean), `keep_alive_timeout` (text), `ssl_timeout` and `placed_at` (datetime). The columns that cast keep their types, the datetime one is untyped, and `attribute`, `decorate_attributes`, `define_method`, and a def below the model take them away. Three wrong kinds are left: `normalizes` with a block that gives another class, `cast` of Rails' own types opened, and `to_s` of a Duration opened. The rule does not make the first: at de6af57c8 `normalizes :uid, with: ->(one) { Date.new(2026, 1, 1) }` on a string column still gives `::String | nil`. Nor does it make the third: there too the columns keep their types when an initializer writes `to_s` and `to_i` of a Duration. The second was not run there.

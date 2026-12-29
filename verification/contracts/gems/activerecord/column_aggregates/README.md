# Column aggregates

What `orders.sum(:price)`, `orders.average(:price)`, `orders.minimum(:price)`, and `orders.maximum(:price)` give, by the type of the column, on a relation with no `limit` and no `offset`.

| the column | `minimum`, `maximum` | `average` | `sum` |
| --- | --- | --- | --- |
| integer, or an enum of integers | Integer | BigDecimal | Integer |
| decimal | BigDecimal | BigDecimal | BigDecimal |
| decimal with a precision and no scale, or scale 0 | Integer | BigDecimal | Integer |
| float | Float | Float | Float |
| string | String | String | String |
| boolean | true or false | true or false | true or false |
| datetime | a time | a number | a number |
| date | Date | a number | a number |

Where no row has a value, the first three give `nil`, and `sum` gives the zero of the column. On a relation made with `none`, `sum` gives the Integer `0` whatever the column is, so `Order.none.sum(:price)` of a decimal column is an Integer.
An enum gives the number that the table holds, not the name.
With `group`, each gives a Hash whose values are what each group gives by itself, and an empty one where there is no group.
`count` is the contract [collection_counts](../collection_counts/README.md).

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it, so the four calls stay `untyped` in an app, for these reasons:

- The column is a name in the call, so a type needs an overload for each column of the model, and a String of SQL (`sum("price * 2")`) names no column.
- A relation with `group` gives a Hash, and the type of a relation does not say whether it has one.
- `sum` of a column that is no integer has two classes, by `none`.
- An average or a sum of a column that holds no numbers is what the database makes of it: SQLite gives a number, and PostgreSQL raises.

## What it stands on

- `calculate` answers for a relation made with `none` by itself, and hands the rest to one of two methods, which end in `type_cast_calculated_value`.
- That method reads a sum of `NULL` as 0, makes a BigDecimal of an average of an integer or a decimal, and has the column's type read everything else.
- `column_aggregates_conformance.rb` runs the four on a table of its own in memory with a column of each type, on four relations: made with `none`, with no row, with rows that hold nil, and with rows that hold values. It also holds each grouped call to what its groups give by themselves.

## What Lean proves

- `sum_is_never_nil`, and `the_rest_give_nil_for_no_value`: the other three give nil where no row has a value, and nowhere else among the relations of the model.
- `sum_of_a_decimal_hangs_on_none` and `average_of_whole_numbers`, and `units_are_whole` of a decimal with no scale.
- `a_group_gives_its_own`.
- `agrees_sound`: the checker that `certify` asks about one run holds each class to the model's.

## What it assumes

- The model speaks of a relation that a `where` or `none` made, on SQLite. With an `offset`, as on the second page of a list, the three give `nil` and `sum` gives 0 though rows have values, which the conformance holds. Of any other option, state, adapter, or type of value it says nothing.
- The type of each column is one of the table above, as SQLite's adapter gives it from the schema. Other types, such as an interval or an array of PostgreSQL, are not in the model.
- The calls name one column. An expression in SQL has no column whose type would read the result, and `sum` with a block adds up records that are loaded. An attribute that a model declares with a type of its own gives what that type makes.

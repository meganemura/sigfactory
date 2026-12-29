# Bulk inserts

What `Order.insert_all(rows)` and `Order.upsert_all(rows)` give: an `ActiveRecord::Result`, and no count.

With a table of one key, rows that have another column beside it, and no option:

| the rows | `insert_all` | `upsert_all` |
| --- | --- | --- |
| none | a Result with no row | a Result with no row |
| a key that is not there | the row is written and its key is in the Result | the same |
| a key that is there | the row is left out, and so is its key | the row is written over and its key is in the Result |
| a name in the first row that is no attribute of the model | raises `ActiveModel::UnknownAttributeError` | the same |
| other columns than in the first row, timestamps aside | raises `ArgumentError` | the same |

- `upsert_all` of rows that hold the key alone has nothing to write over, so it leaves a key out that is there, as `insert_all` does.
- The columns are compared once the timestamps of the table are added to each row, so one row may give `created_at` and the next may not.
- `returning: false` gives a Result with no row.

`update_all` and `delete_all`, which give a count, are the contract [row_counts](../row_counts/README.md). There such a name raises `ActiveRecord::StatementInvalid` instead, as the conformance holds for `update_all(colour: 5)`.

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it, so both calls stay `untyped` in an app.
The class of the result is the same with every adapter of Rails, and a type of it needs `::ActiveRecord::Result` among the signatures that the app reads.
Which rows the Result holds hangs on the database: one that has no `INSERT ... RETURNING` gives a Result with no row.

## What it stands on

- Both methods end in `InsertAll.execute`, which gives an empty Result for no rows, and else what `exec_insert_all` gives.
- `extract_types_for` raises for a name that the model has no column for once an alias of an attribute is read as its column, and `verify_attributes` for a row of other columns, both before the statement runs.
- `bulk_inserts_conformance.rb` runs both on a table of its own in memory that holds two rows, and hands the contract the keys of each Result and the table after it.

## What Lean proves

- `insert_keeps_the_rows`: insert_all leaves every row that was there as it was.
- `insert_gives_at_most_the_rows` and `insert_grows_by_its_result`: its Result has a row for each row that the table grew by.
- `upsert_gives_every_row`: the Result of upsert_all has a row for each row it was given, where the rows have a column to write over.
- `unknown_names_change_nothing`.
- `agrees_sound`: the checker that `certify` asks about one run holds each result, and the table after it, to the model's.

## What it assumes

- The model speaks of the class methods on SQLite, with rows of whole numbers. Of any other option, state, adapter, or type of value it says nothing.
- The rows hold a column beside the key that may be written again (none of `attr_readonly`), and `returning:`, `update_only:`, `on_duplicate:`, and `record_timestamps:` are not given. The model has none of the four; the conformance holds what rows of the key alone and `returning: false` give.
- The table has one key. It is the only unique index, and `unique_by:` is not given. Under another unique index `upsert_all` raises `ActiveRecord::RecordNotUnique` for a conflict there, and `insert_all` leaves the row out, which the conformance holds.
- No other constraint of the table refuses a row: no check, no foreign key, and no column that may not be nil and that the rows leave out. What the calls do with such a row is left out.
- The model is no subclass that shares its table with others, where Rails adds the name of the class to each row.
- The rows name columns, and no alias of one: an alias is read as its column in every row only where the first row has one.
- No two rows of an `upsert_all` have the same key. The model writes them one after the other, as SQLite does, and PostgreSQL refuses them.

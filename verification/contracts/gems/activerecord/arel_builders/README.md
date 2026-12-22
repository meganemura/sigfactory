# Arel builders

The two objects Active Record hands to code that builds SQL itself: `Order.arel_table` and `Order.where(paid: true).arel`.

## What the gem ships

- `arel_table` of a class gives an `Arel::Table`.
- `arel` of a relation, an association relation, or a collection gives an `Arel::SelectManager`.

`Arel::Table#[]` and the predicates on a column stay untyped: a chain of them gives many classes.

## What it stands on

- Each keeps its object in a variable. The marker lines of `stands_on` show the line that fills it and each line that clears it. Rails 8.2 writes the new table where 8.1 writes nil, and the list of reviewed bodies says so.
- The app's code may not write `@arel_table` or `@arel` where the reader can read it.
- `arel_builders_conformance.rb` reads each twice, clears it as Active Record does, and reads again, on tables of its own in memory.

## What Lean proves

`ArelBuilders.lean` models the variable as a sequence of reads and clears.

- `read_is_made`: after any steps, a read gives an object that the reader made.
- `twice`, which `certify` asks about, gives the classes of a read before and after a clear, and that the second object is a new one.

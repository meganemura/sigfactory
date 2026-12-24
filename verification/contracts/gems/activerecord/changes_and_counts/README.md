# Changes and counts

What a record says it changed, `order.previous_changes`, and a count asked in SQL, `Order.count_by_sql("SELECT COUNT(*) ...")`.

## What the gem ships

The types are the ones the gem ships (`gives`).

- `changes`, `previous_changes`, and `saved_changes` give `::Hash[untyped, untyped]`. A record that was saved gives a hash with indifferent access and one that was not a plain empty hash, so the type is the class both share.
- `count_by_sql` gives an Integer: it ends in `to_i`.

`attributes` is left out: Rails 8.2 builds its hash in four classes, and many methods write the set of attributes it reads.

## What it stands on

- The marker lines of `stands_on` in the locked Active Model and Active Record: the three readers, the two trackers, every method that writes the variable that holds one, and `count_by_sql` with the two `with_connection` that hand on what its block gives.
- `changes_and_counts_conformance.rb` changes, saves, and reloads a record on a table of its own in memory, and counts in SQL.

## What Lean proves

`ChangesAndCounts.lean` models the tracker a record holds.

- `changes_are_a_hash` and `last_changes_are_a_hash`: every tracker gives a Hash, also where the record holds none yet.
- `count_is_an_integer`: `to_i` gives an Integer wherever it gives a value.
- `agrees_sound`: the checker that `certify` asks about takes the classes of a run only where each is one of these.

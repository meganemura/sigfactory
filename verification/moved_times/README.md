# Moved dates and times

`Date.today.tomorrow` ends in `advance` of the object, so a class below `Date` or `Time` that answers a step of a move can change what the move gives.
Each file holds forms for `verification/constant_elements/shop_groups.rb`, which runs them in a copy of an app and prints the class that Ruby gives beside the type that is written.

| File | What it asks |
|---|---|
| `moves_off.rb` | the app changes a step on `Time`, `Date`, or the zone itself |
| `moves_below.rb` | a class below `Date` or `Time` in `app/` answers a step |
| `moves_init.rb` | the same class in `config/initializers/` or `lib/` |
| `moves2.rb` | the same by other names and through a module, and `Date.current` |

At e0bfadf06 a class in an initializer or in `lib/` was not seen: `advance` gave 1 where the type said `::Date`. At 513225b40 none of the forms is wrong.
The plain moves are in `verification/library_values/moves.rb`: 8 kinds of time with 99 calls each, none wrong.

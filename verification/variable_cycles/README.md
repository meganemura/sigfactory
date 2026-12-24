# Instance variables that read each other, and `find` with an id that may be nil

The rule at 7ddb470f0 lets a variable wait for a write that got its type a round late (`Results.waiting_rows`), and lets the rounds read `find` with an id that may be nil.

`random_cycles.rb` runs the rounds of random cycles through `Results` of CHECKOUT, and says where they end:

```
CHECKOUT=<a checkout of sigfactory> bundle exec ruby random_cycles.rb 4000 [apart|owners|line]
```

| 4,000 cycles each | at 7ddb470f0 | its parent d89c79e1c |
|---|---|---|
| each write on its own line (`apart`) | all end, no wrong type | 9 do not end |
| a class and its superclass (`owners`) | all end, no wrong type | 4 do not end |
| several writes on a line (`line`) | 61 do not end, 11 wrong types, 5 of them by the waiting | 5 do not end, 6 wrong types |

`shop_forms.rb` and `replaced_find_forms.rb` are groups for `verification/constant_elements/shop_groups.rb`, which prints what each method gives in a booted shop beside its type.

## What the rule needs

1. **Two writes of one variable on one line.** `@user = @copy; @user = JSON.parse("1")`, or the same in the arms of a ternary. The reason names path and line, and `find` takes the first write there, which has a type, for the untyped one. The untyped write then waits for good, and `@copy = Customer.new` with `@copy = @user` gives `@copy` the type `Customer?` while it holds an Integer. The parent leaves it untyped. A row may count as late only where every write of its name on that line has a type.
2. **A reason that names a write with a type.** `KEYS_LOST` starts with the same words, and is given to a write that does have a type. Its row is then late in every round. `keys_lost.rb` shows `@copy: String?` where the value may be a hash; the parent leaves both untyped. No form reached it in a booted shop, where such a hash was `Hash[untyped, untyped]` before. A row with that reason must not count as late.

## What holds

- `find(nil)` raises on a model, a relation, an association, and a loaded association.
- A `find` of the model, of `ApplicationRecord`, of a module the model or `ActiveRecord::Base` extends, and of `extending` keeps the call untyped.
- The app's own `find(id)` in a class that is no model keeps its own type.

## Wrong before the rule too

A module that `ActiveRecord::Relation` prepends with a `find` or a `find_with_ids` of its own: `Coupon.all.find(1)` is typed `Coupon` at the parent as well, while the method gives a Symbol. The rule adds the calls whose id may be nil to these.

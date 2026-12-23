# Should `Tagging.group(:tag_id).count` have the type of a Hash?

## What is unsure

`count` gives an Integer, and a Hash on a relation that `group` made.

```ruby
def self.unread_counts = group(:story_id).count
```

A type for it needs a class of its own for a grouped relation, since every method that a group changes must lose its type there.
Such a class was written behind a switch and is gone: it gained almost nothing, and one way to use it was wrong.
`group(:id).tap { _1.unscope!(:group) }.count` is an Integer, as is `count` after `group_values = []`, and the class said Hash.

## What the code does now

`group` gives an untyped value (`Registry`), so everything after it is `untyped` too.

## Size

Measured at 060a506b3 on 2026-12-23, with types from bodies and interfaces on, and only names of columns as Symbols typed.

| Application | Untyped places |
|---|---|
| Lobsters | 831 to 830 |
| CodeTriage | 367 to 367 |
| Campfire | 1,012 to 1,012 |

Writebook was not measured; its one `group` is followed by `distinct`, which the class left untyped.
In Lobsters two more variables hold such a count, and a line of `lib/tasks/migrate.rake` that may write any variable keeps them untyped.

## What would settle it

More places that hold such a count, in the target applications or in new ones.
The type then belongs in a contract that reads the bodies of `group`, `count`, and the calculation behind them, and that goes away where a text takes the group back in place.

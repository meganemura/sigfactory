# A moved time beside other code

The type of `Time.current.beginning_of_month` stands on what `Time#change` and its kin give, so code that runs after the boot and answers one of those names must take the type away.
The change under review narrows that in two places: a class of the texts below another one, such as a migration with its `def change`, is no time, and a module that the texts show whole counts by its own methods alone.

- `texts.rb` asks the rule alone of 49 texts, three of them controls: `SIGFACTORY=<checkout> bundle exec ruby texts.rb`, about a minute.
- `shop_cases.rb` runs the forms in a booted Shop, one form a run (`ONLY`). Ruby's values come from `../views_and_cycles/truth.rb`. A row whose value has no literal says `HOLE` beside a right type, so read those by their type: a time in the zone for `right`, `right_less`, and `concern_block_right`, a `Time` for `low_right` and `low_beside`.

## What was found

Run on 801fabb04, with the commit below it, 46b9e5d2d, beside it.

| Form | 46b9e5d2d | 801fabb04 | Ruby |
| --- | --- | --- | --- |
| An app's module with no such method, prepended in a def (`right`) | untyped | a time in the zone | a time in the zone |
| An initializer's method that prepends a library's module, `Arel::Math` (`outside_library`, `inside`) | **a time in the zone** | **a time in the zone** | an Arel node |
| The same line in a file that the check reads (`by_path`, `inside_checked`), or in a migration (`migration_later`) | untyped | untyped | an Arel node |
| A module with a `method_missing` (`missing`, `missing_own`) | not run | untyped | a String |
| A concern whose block prepends a library's module (`concern_block`) | untyped | untyped | an Arel node |
| A module prepended to the class side (`class_side`, `class_side_library`) | not run | untyped | a Date |
| A class below a constant that a script gives `Time` (`stamp`, `stamp_lib`, `stamp_made`), or with two parents (`two_parents`) | untyped where run | untyped | a String |

The one wrong type comes from `ClosedWorld.late_mixins`, which is asked of the checked files alone. A mixin in a def of `config/initializers/`, which the check does not read, is seen only where the module's own text is one of the app's. A library's module has none there.

## Kept by the rule alone

These texts keep the type in `texts.rb` on 801fabb04 and not below it. In the Shop another guard held the ones that were run, so no wrong type was written:

- A parent whose name the texts give to another class (`Stamp = Time`), at one or two steps, and a class with two parents. `derived_classes` asks `constants_given` of the class's own name alone.
- A library's module with the last name of an app's module, by its path, in the library's own module, or through an autoload. `modules_shown` goes by the last name. The booted facts list a library's module that a checked file names, which holds it.
- A module whose class extends a library's hook. Neither the text nor the booted app is asked what the module extends.
- A `const_set` under a computed name. `constant_writes` gives nil for it, and `modules_shown` does not ask for nil.

## At 4698e30d9

The files that the check leaves out are asked what they do to a method later. `outside_library`, `inside`, `by_path`, `concern_block`, `missing_own`, both forms with two classes, and the new ways that start with `outside_` are untyped, and `right_alone` keeps its type. One cause is left, in the contract and not in the reading: `Time#minus_with_duration` calls `other.until(self)`, and the row of `TimeWithZone#-` names `ActiveSupport::Duration#ago` alone, whose alias `until` is. So `outside_duration` and `until_app`, which define `until` anew, are **wrong**: a time in the zone where Ruby gives a String. Main has no type there.

`right` and `right_elsewhere`, where the late code touches another class or adds nothing, are untyped too. That is the safe side.

At e47f3298b the rows name `until` and the other names whose value becomes the result. All of the forms were run again there, with `class_side_library`, `two_parents`, and `outside_current`: every one that code replaces is untyped, and `right_alone` keeps its type. The rows leave out the names that a body calls and whose value goes on in another shape, such as `minus_without_coercion`, as the rows on main do.

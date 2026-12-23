# Attack on "A collection that changes keeps its class", version 1

Checked with Steep on texts that carry the notes by hand (`notes.rb` in an empty folder beside `notes_cases.rb` as `cases.rb`, 58 forms, Steep's own joins), each run in Ruby 3.4.10, and on main 703a8279 with `bin/probe` (`main_cases.rb`, `overload_cases.rb`; Steep and scarp agree). No head exists yet, so this judges the paper alone.
Main leaves every form of 1 to 5 untyped today, so each would be a new wrong type.

## Five ways past the rule

1. **A note takes nil away.** `if c; x = [1]; x << "a"; end; x` is `Array | nil` without a note and `::Array[untyped]` with `# @type var x: ::Array[untyped]`. The same after `x = [1] if c`, `case`, `while`, `rescue`, `c && (x = [1])`.
   Way out: T of a local that is no parameter always has nil: `::Array[untyped]?`. A plain write narrows it again (`x = [1]; x << "a"; x.last` is untyped with that note), so nothing is lost where the write is sure.
2. **The value of a write has the type of its right side.** `(x = [1]).each { x << "a" if x.size < 2 }.last` and `(x = [1]).tap { x << "a" }.last` give `::Integer`; the value is `"a"`. The receiver is no noted name, and nothing changes a collection on it, so H4 is silent.
   Way out: hold the def where a write of a collection to a noted local is used as a value (its parent is no statement list), but for the right side of another plain write: `y = x = [1]` reads right.
3. **The same object read again from its source.** `x = LIST; x << "a"; LIST.last`, also with `ARGV`, `$LOADED_FEATURES`, and `other.list` where a signature types `list`. The change goes through a noted name, the read does not. H3 names calls on self alone.
   Way out: hold the def where an unsafe name gets its value from anything but a new collection, a noted name, or a name whose own type is widened everywhere (W3): so a constant, a global, and a call on any receiver, unless the call is known to give a new one.
4. **An overload chosen by the elements.** With `def pick: (::Array[::Integer]) -> ::Integer | (::Array[::String]) -> ::Symbol`, `pick(x)` with `x: ::Array[untyped]` is `::Integer`; the value is `:text`. `Overloads` guards an argument that is `untyped`, not one that holds it.
   This is a hole on main as well: `P.new.pick([x])` with an untyped `x` (`overload_cases.rb`). The rule writes many more such lists, so the guard has to come first: an argument type that holds `untyped` anywhere counts as an untyped one there.
5. **H6 is a list of calls.** `Module.new { def size = :odd }.send(:extend_object, x)` gives `x.size` as `::Integer`. `def x.size`, `class << x`, and `extend` in another def are caught by ReplacedCalls on main, by the name; keep that before the widened type.
   Way out: ask ReplacedCalls for the class claim, and add `extend_object` to what it reads as an extend, in place of a list here.

## To settle in the text

- **"Does not accept each value stored" (H4)** has to mean what `CollectionFlow.typed` means: an untyped value is not accepted. `[2].concat(x).last` and `[2].push(x.first).last` are `::Integer` in the checker, and no refusal is printed.
- **Joins.** `(c ? x : [2]).first` and `{ b: 1, **x }[:a]` are `::Integer` under Steep's own join. The rule stands on the exact joins of the rounds. Say so, and keep a case for `**x`.
- **A block's own names** (`_1`, `it`, a shadowing `|x|`) are H2. `[[1]].each { it << "a" }.first.last` is `::Integer` in the checker, so H2 has to see `it`.

## Your questions

1. W1: 1, 2, and 3 above.
2. H6 and the class claim: 5. The class itself held in every form I tried.
3. `widen` on a generic class that is no collection is right for `Enumerator[E, R]`: both parts may hold the changed list. `e = [1].each; x = e.each { 1 }; x[0] = "a"; e.next` needs `e` widened, so W1's "types as a collection" has to include every generic class, not Array and Hash alone. Read and not run: `widen` also has to go into type aliases (`type ids = ::Array[::Integer]`), interfaces with arguments, intersections, and the result of a proc type; and a class with no arguments below a filled one (`class Ids < ::Array[::Integer]`) keeps its elements' type through `widen`, so hold the def there.

## What held

The other forms, among them a splat, `+`, `|`, `zip`, `to_h`, `inject`, `fetch`, `dig`, `merge`, `catch`, a proc that gives the list, a set that holds it, and a local of a block.

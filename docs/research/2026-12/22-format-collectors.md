# The type of `format` in `respond_to do |format|`

Controllers call `format.html`, `format.json`, and `format.any` on the object that `respond_to` hands to its block.
That object was untyped, so a misspelled format was found only when a request asked for it.
It now has the class that Action Controller makes, `ActionController::MimeResponds::Collector`, whose methods the booted app names: one for each registered format.

## What the type stands on

`respond_to` holds `collector = Collector.new(mimes, request.variant)` and yields that object.
The type holds while three things do:

- the constant `Collector`, looked up from that body, is Action Controller's class,
- `new` on it is Ruby's own,
- nothing answers `respond_to` in front of Action Controller's.

A contract can now say this as `makes:`, the class whose `new` makes the value.
The booted app answers for what the boot did, and the app's texts for what may come later.
The type takes one thing for granted: no code replaces a value of a library under a name that its text hides, such as one it computes or one inside a string it runs.

## Counterexamples that decided the form

Five types of this shape were tried together: this one, `tag`, `arel_table`, `arel`, and `flash.now`.
A search found 31 programs that Rails runs and that broke one of them, with 22 causes.
Each round closed the calls that the last one had used, and the next round used other calls: `const_set`, then `send(:remove_const, …)`, then `try(:const_set, …)`, then `pass(mod, :Collector, other, &:const_set)`.

A list of the calls that may write a constant is never whole, so the rule no longer has one.
It asks which texts hold the name.
Any symbol or string of the name counts, whoever takes it, in every file of the app: `:Collector` or `"ActionController::MimeResponds::Collector"`.
So does an assignment to the constant.

A first form also counted every name that a text computes, where a call that can write a constant or a method took it, and every string that is run.
It took the type away in Campfire for `relation.public_send(direction, size)`, a call that has nothing to do with formats, and it needed about 300 lines.
A program that replaces Action Controller's class in such a way is not one that people write, so the type now takes it for granted that no code does, and says so.

The other four types were dropped.
`tag` and `flash.now` keep their object in an instance variable that a `render` with `assigns:` or a YAML document can fill, with no text that names the variable.
`arel_table` and `arel` run on the class or the relation that calls them, and a subclass or an `extending` block can answer first.

## Limits

- A name that the text computes, and a string that is run as Ruby, are not read (above).
- Code of a gem that runs after the boot is not read, nor is a file outside the app.

## Measured

With types from bodies on, before and after, on the branch this one stands on:

| App | Calls with a typed receiver | Gained | Lost |
| --- | --- | --- | --- |
| Lobsters | 2,630 to 2,713 of 5,535 | 83, all on a collector | 0 |
| Writebook | 581 to 619 of 1,480 | 38, all on a collector | 0 |
| Campfire | 726 of 2,526 | 0 | 0 |

No other type changed, and the checker reports nothing new in the three apps.

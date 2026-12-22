# Wide types for a rename

A rule on paper gives a rename tool a second answer for a variable that is untyped only because a read may come before a write: the union of the writes, with nil. A second rule reads a call on `T | nil` as a call on `T`.

## The reason that is printed is the first one, not the only one

The paper takes the wide answer where the reason for `untyped` is the order of a read and a write and nothing else. The decision for a view's variable returns at the first reason it finds, so an order reason says nothing about the others. `view_writers.rb` writes two such views into a copy of the shop. On main e8c48833:

| Variable | The one reason printed | What it hides |
|---|---|---|
| `@note` in the views of notes | `NotesController#index` renders before it writes it | `BoardsController` renders `notes/show` with a `Customer`, where the notes have a `Coupon` |
| `@heading` in the layout | a controller can render the layout before a callback writes it | `PagesController`, with no class in common below Rails' own, writes a `Customer` where the others write a `Coupon` |

With `Coupon | nil` as the wide answer, a rename of `Customer#code` would edit the method and leave the template, and the page would raise. No code gives that answer yet, so this was read and not run.

The condition: do not start from the reason. Collect the writers first, without asking for the order: every controller in whose view a template of the group can run, layouts included, each template that writes the variable, and each helper that does. Where that set is not known, both answers are `untyped`. Where it is known, the wide answer is the union of all of them with nil. The order then decides the narrow answer alone. A value that rests on a wide type is wide itself, a partial's local among them.

A variable of a plain class already gets `T | nil` in both answers, so the rule has work in views alone.

## A call on a receiver that may be nil

tydy has this rule since its commit a9f9254, and the measurements run a later one. `nil_names.rb` renames through such a call in 8 projects: 3 change what the call gives.

- Nil answers the new name by a def that no signature declares, so the call no longer raises.
- Nil has a `method_missing` that knows the old name, or a module of computed names, and no signature says so. tydy prints an assumption there, and writes.

tydy reads what nil answers from the signatures. The condition: ask the booted app's nil for its methods and for the owner of its `method_missing`, and write both into what the rename tool reads.

What the rule leaves refused today is the form of the type. It takes a union of plain class names and nil. sigfactory writes a record as an intersection, `(::Coupon & ::Coupon::_Unsaved) | nil`, and tydy refuses that union, though it reads the same intersection without nil. The class decides there too, as long as no interface of the intersection declares the name.

```bash
ruby verification/wide_types/view_writers.rb <a copy of the shop>
bundle exec ruby verification/wide_types/nil_names.rb <a checkout of tydy>
```

# The state of a record

What a record answers about itself: `order.new_record?`, `order.persisted?`, `order.destroyed?`, `order.previously_new_record?`, `order.previously_persisted?`, `order.readonly?`, `line.marked_for_destruction?`.

## What it writes

Each of the seven questions gives `bool`. None gives nil.

## What the gem ships

One type for each question (`gives`).

- `persisted?` is `!(@new_record || @destroyed)`. Ruby sends `!` to the first truthy flag or to `@destroyed`. A foreign value can define `!` to return 42. The type therefore depends on both flags, their writers, and the built-in negation of true, false and nil.
- `new_record?`, `destroyed?`, `previously_new_record?`, `readonly?`, and `marked_for_destruction?` each give what one variable holds. Each stands on its own body and on every def of Active Record that writes its variable. Each write puts true or false there, or what the same variable of a record held before (`becomes`, and a rollback).
- `previously_persisted?` is `!new_record? && destroyed?`, so it gives false or what `destroyed?` gives.

A model that defines one of these methods itself declares it in its own skeleton, which hides the module's.
A file of the application that writes one of the variables on an object that is not plain keeps that question untyped.

These keep the questions that read a variable untyped too, since a record may hold nil then:

- A class of records with an `initialize` of its own. It may leave out `super`, or ask before it.
- A def in the application of `init_internals`, `init_with_attributes`, `init_with`, `encode_with`, `marshal_load`, or `marshal_dump`, and a call of `init_with` or `init_with_attributes` for `new_record?` and `persisted?`.
- A constant that a text gives a value itself, asked for `allocate`.

`becomes` copies the answers of `new_record?`, `previously_new_record?`, `destroyed?`, and `marked_for_destruction?` to a record of another class. So a class with its own def of one of them keeps that question untyped on every record, and `previously_persisted?` with it.

## What it stands on

- The marker lines of `stands_on`, and the reviewed bodies of the defs that hold them.
- `record_states_conformance.rb` asks all seven questions of a record that is new, saved, updated, read, a dup, reloaded, changed to another class, rolled back, marked for destruction, readonly, deleted, destroyed, and built from a coder. It says of each answer whether it is `true` or `false` itself.

## What it assumes

- Only Active Record writes the variables, before it gives the record to anyone. `Order.allocate` with no `init_with` gives an object that holds none of them, and there the questions give nil.
- A record that YAML builds comes from what `encode_with` wrote, which holds the answer of `new_record?`.

## What Lean proves

`RecordStates.lean` models the five variables and the steps that write them.

- `library_keeps_them_bools`: for every application, after any sequence of steps, each variable holds true or false.
- `every_question_gives_a_bool`: then each of the seven questions gives true or false.
- `persisted_gives_a_bool`: `persisted?` gives a boolean when both flags hold booleans.
- `foreign_negation_breaks_persisted`: a foreign flag can return a non-boolean from `!`.
- `an_outside_write_breaks_it`: another value written from outside is what a question gives, which is why the contract assumes that no gem writes one.
- `agrees_sound`: the checker that `certify` asks about one run holds the answers of each step to the model, and each written return to `bool`.

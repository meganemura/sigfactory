# Never blank

`blank?` and `present?` of numbers, times, dates, and zoned times: `revoked_at.present?` on a `TimeWithZone?` column.

## What it writes

- `Numeric`, `Time`, `Date`, `DateTime`, and `ActiveSupport::TimeWithZone`: `blank?` gives `false` and `present?` gives `true`.

These are literal types, not `bool`, as in `../blank_literals/`. With them, `x.present?` on a `TimeWithZone?` is `bool`, the union of `true` and nil's `false`, and Steep and scarp drop nil from `x` after it.

The gem ships the ten types (see "What the gem ships" in `../../../README.md`). It withholds one in an application where Ruby does not find the method in the file of Active Support that the marker names, as when the application defines it again, with the reason in `sigfactory untyped`.

## What it stands on

- The ten bodies, in `lib/active_support/core_ext/object/blank.rb` (Numeric, Time), `core_ext/date/blank.rb`, `core_ext/date_time/blank.rb`, and `time_with_zone.rb`, each one literal, by a marker in each.
- `never_blank_conformance.rb` runs on the bundle's own Active Support. It notes what each method gives and the file Ruby names for it, and checks that each method is the owner's own and takes no argument.
- The contract writes nothing when the conformance did not run, and stops the run when it saw other values than the signatures say.

## Why it is right

Each body is one literal and reads nothing, so the reviewed body is the proof.

## What Lean proves

`NeverBlank.lean` models the ten literal bodies, each with a receiver it does not read.

- `blank_is_its_literal` and `present_is_its_literal`: for every app, each method gives the same value whatever the receiver.
- `present_is_not_blank` and `never_blank`: present? is the negation of blank?, and no owner is blank.
- `agrees_sound`: the checker that `certify` asks about one run holds what each call gave to its body, and each written return to that body's literal type.

## What it assumes

- No file of the application defines these methods again, on an owner or on a subclass of one. The gem checks this where it ships the types: it asks the booted application where each method is defined, and what answers the name ahead of the owner.

## Composition with core_ext

Without literal evidence, keep both boolean predicates on TimeWithZone.
After checking the observations, replace the two standalone boolean
reopenings from core_ext with the literal pair. Keeping both copies
makes RBS reject the class. Object keeps its boolean predicates.

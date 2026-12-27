# Zone times

The time in the app's zone: `Time.zone`, `Time.current`, `Time.zone.now`, and `Time.zone.at(seconds)`.

## What the gem ships

- `Time.zone_default` and `Time.zone` give an `ActiveSupport::TimeZone`.
- `Time.current` gives an `ActiveSupport::TimeWithZone`, as `now` and `at` of a zone do.
- `Date.current`, `Date.tomorrow`, `Date.yesterday`, and `today` of a zone give a `Date`. `DateTime.current` gives a `DateTime`, which is a `Date`: Ruby finds it ahead of the one of `Date` on that class, so `Date.current` has its type only where this one has too.

## Where it stays untyped

`Time.zone`, `Time.zone_default`, and `Time.current` read a setting, so they keep the skeleton's type where:

- the booted app has no default zone (`config.time_zone = nil`), since `Time.zone` is then nil and `Time.current` a plain `Time`,
- the app's code calls `Time.zone_default=`.

Numeric zone lookups search the shared array from `ActiveSupport::TimeZone.all`. If the app may change or pass on the array, `Time.zone`, `Time.current`, `Date.current`, `Date.tomorrow`, `Date.yesterday` and `DateTime.current` keep the skeleton’s type. A query such as `all.map(&:name)` or a copy with `all.dup` leaves the array alone.

`Time.zone` and `Time.zone_default` also keep it where a class inherits from `Time`: the default is a variable of the class object, so `Zip::DOSTime.zone_default` of rubyzip is nil.
`Time.current` names `::Time` in its body and reads no self, so such a class takes its type away only by a `current` of its own.

`Time.current`, and `now` and `at` of a zone, also keep it where the checked code may give a zone a method of its own: a class under `ActiveSupport::TimeZone` that defines `now`, a `define_singleton_method(:now)`, or a mixin that runs after the boot.
A definition or a mixin under a name that a text computes counts where the text spells the name ([the names in sight](../../../../../docs/research/2026-12/22-names-in-sight.md)).

`Time.zone = nil` takes no type away: `Time.zone` gives the default again.

## What it stands on

- The marker lines of `stands_on` in the locked Active Support.
- `zone_times_conformance.rb` sets the zone each way `Time.zone=` takes one, reads each method, and puts back what it found.

## What Lean proves

`ZoneTimes.lean` models the zone kept for a thread and the default.

- `zone_is_a_zone`: with a zone for the default, `Time.zone` is a zone after any writes.
- `current_is_in_a_zone`: `Time.current` then takes the branch that asks a zone for its time.
- `agrees_sound`: the checker that `certify` asks about holds each zone the conformance read to the model.

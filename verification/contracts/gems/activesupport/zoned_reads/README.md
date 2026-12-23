# Zoned reads

What the methods of a time in the app's zone give: `created_at.strftime("%F")`, `story.created_at.month`, `Time.current - created_at`, `expires_at.past?`.

A column of a time already has the type `ActiveSupport::TimeWithZone`, and so does `Time.current`.
Every method of it but `blank?`, `present?`, and what Comparable gives is untyped.

## What it writes

The methods that `active_support/time_with_zone.rb` defines on the class itself:

| Methods | Type |
| --- | --- |
| `year`, `mon`, `month`, `day`, `mday`, `wday`, `yday`, `hour`, `min`, `sec`, `usec`, `nsec`, `to_i`, `tv_sec` | `() -> ::Integer` |
| `to_f` | `() -> ::Float` |
| `to_date` | `() -> ::Date` |
| `to_s`, `httpdate`, `rfc2822`, `rfc822` | `() -> ::String` |
| `strftime` | `(untyped format) -> ::String` |
| `xmlschema`, `iso8601`, `rfc3339` | `(?untyped fraction_digits) -> ::String` |
| `to_fs`, `to_formatted_s` | `(?untyped format) -> ::String` |
| `past?`, `future?`, `today?`, `tomorrow?`, `next_day?`, `yesterday?`, `prev_day?` | `() -> bool` |
| `before?`, `after?` | `(untyped other) -> bool` |
| `between?` | `(untyped min, untyped max) -> bool` |
| `+`, `since`, `in`, `ago` | `(untyped other) -> ::ActiveSupport::TimeWithZone` |
| `advance`, `change` | `(untyped options) -> ::ActiveSupport::TimeWithZone` |
| `-` | `(::ActiveSupport::TimeWithZone) -> ::Float`, `(::Time) -> ::Float`, `(untyped) -> untyped` |

The parameters keep the shape of the skeleton, so no call that runs is refused.
`-` gives a Float for another time and a zoned time for a number or a duration. An argument the checker does not know leaves the result untyped.

## Why each body gives that

Every method reads `utc` or `time`, and both are a `Time`:

- `initialize` makes `@utc` with `Time.utc` from what it is given, or keeps it where it is a `Time` in UTC.
- Where it is given a local time instead, `@time` is kept as it is when it answers `utc?` with true, and made with `Time.utc` when not. So `ActiveSupport::TimeWithZone.new(nil, zone, DateTime.now.utc)` holds a DateTime, and `-` then gives a Rational. Rails itself hands `new` a Time in each of its own calls: `Time.zone.local`, `parse`, `strptime`, `iso8601`, the wrapper of a forwarded method, and `change`.
- `utc` and `time` add an offset to the other one, which gives a Time again.

`+` gives `utc + other` in the zone. A duration of months or years goes to `method_missing`, which sends `+` to `time` and wraps the Time it gives.
`before?` and `after?` are aliases of Comparable's `<` and `>`, which give true or false or raise.
`to_fs` ends in `to_s` of what a formatter gives, in `strftime`, or in `to_s`.

## Where it stays untyped

- A text of the app makes such a time by itself: it calls `new` or `allocate` on the class, or hands the class to something that may. A text that only asks `is_a?(ActiveSupport::TimeWithZone)` or names it in a `when` makes none.
- A class inherits from `ActiveSupport::TimeWithZone`, in the booted app or in a text.
- The app gives the class a method of the name, as every shipped type asks.
- For `-` alone: `Time` has a public method that neither Ruby nor Active Support wrote, on `Time` or on a module it mixes in, `Object` and `Kernel` aside. The zoned time forwards every name it does not define to its `Time` and wraps what acts like a time, so such a method that gives a DateTime in UTC makes a zoned time that holds one, as the direct `new` above does. The booted app lists those methods, and a text that opens `Time` counts as one. The four apps measured here have none.

## `Time.current` in two more apps

`Time.current` keeps the skeleton's type in Writebook and Campfire, for two reasons that say nothing about it.

**A class below Time.** The gate `default_time_zone` asks that no class inherits from `Time`, since `Time.zone_default` is a variable of the class object: `Zip::DOSTime.zone_default` is nil, and `Zip::DOSTime.zone` too. Both apps load rubyzip, which defines that class.
`Time.current` does not read self: its body is `::Time.zone ? ::Time.zone.now : ::Time.now`. So it gets a gate of its own: `Time.zone_default` holds a TimeZone, no text names the state behind it, and each class below Time answers `current` with Time's own method.
`Time.zone` and `Time.zone_default` keep the old gate.

**A name that a text computes.** `now` of a zone is held to texts that cannot answer the name ahead of the library.
Campfire has `relation.public_send(direction, size)`, which could define a method of any name, on whatever `relation` is.
A type of a value that a library holds stands on the premise that no code hides the name of what it writes (`Contracts::LIBRARY_VALUES`), and this contract states it already. So a definition whose name the text computes takes the type away only where a text also spells the name, as a symbol or a string, for something to take. A definition that gives the name, and a mixin that runs after the boot, take it away as before.
This holds for each closed member of a contract that states the premise, and for no other.

## What is left out

`5.minutes`, `1.hour`, and the other durations stay untyped.
Their class, `ActiveSupport::Duration`, is no Numeric, and Ruby takes one where a signature asks for a Numeric: `sleep 5.seconds`, `http.open_timeout = 7.seconds`, and `Time.now - 1.day` all run, and a checker that knows the class refuses each.
`Duration & Integer` would pass those calls, and it is not true: `is_a?(Integer)` says true, and `case 5.minutes when Integer` does not match.
So `1.hour.ago` is untyped too. A comparison with it is not: `created_at > 1.hour.ago` gives bool whatever stands on the right.

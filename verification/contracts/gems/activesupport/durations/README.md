# Durations

What a length of time and the times counted from it are: `5.minutes`, `2 * 1.day` read from the other side, `1.day.ago`.

## What it writes

| Methods | Type |
| --- | --- |
| `Numeric#seconds`, `minutes`, `hours`, `days`, `weeks`, `fortnights`, `Integer#months`, `years`, and the singular of each | `() -> ::ActiveSupport::Duration` |
| `ActiveSupport::Duration#+`, `-`, `*`, `%` | `(untyped) -> ::ActiveSupport::Duration` |
| `ActiveSupport::Duration#-@` | `() -> ::ActiveSupport::Duration` |
| `ActiveSupport::Duration#to_i` | `() -> ::Integer` |
| `ActiveSupport::Duration#ago`, `until`, `before`, `since`, `from_now`, `after` | `() -> ::ActiveSupport::TimeWithZone`, and `untyped` with an argument |
| each public method of `Integer` or `Float` that a Duration does not define | `untyped`, for any arguments |

## Why each body gives that

- A unit hands its number to a constructor of Duration's own (`minutes(self)`), and that one ends with `new`.
- `+`, `*`, `%`, and `-@` end each way with `Duration.new` or `Duration.build`, or raise a `TypeError`. `-` is `self + (-other)`, on itself.
- `to_i` asks the number for its `to_i`, and Ruby's Integer, Float, and Rational and BigDecimal give an Integer.
- `ago` and `since` with no argument start from `Time.current`. The booted app says whether a default time zone stands (`current_time`), so that is an `ActiveSupport::TimeWithZone`, and each step of the sum (`since`, `advance`) gives one for one.
- A Duration sends every other name to its number in `method_missing`. The gem asks the booted app which public methods of a number it lacks, and declares each untyped. So `5.minutes.agoo` is refused, and `5.minutes < 600` is not.

## A Duration is no number

`5.minutes.class` is `ActiveSupport::Duration`, but `5.minutes.is_a?(Integer)` is true, since the class asks its number too (`is_a?`, `kind_of?`, `instance_of?`).
`===`, `when`, `in`, and `grep` ask the object itself, in C, and answer false.
The signatures of Ruby know nothing of a Duration, so three parts of the gem go with this contract:

- `lib/sigfactory/class_tests.rb`: code that asks a Duration for its class with one of those three names keeps no type, because the checker takes the branch for one that never runs.
- `lib/sigfactory/duration_sums.rb`: a method of Ruby's own that is handed a Duration keeps no type. `60 * 5.minutes` is a Duration and RBS says Integer, and `Date.today + 1.hour` is a time with a zone.
- The same file leaves out what the checker reports of such a call, since `Time.now - 5.minutes` runs.

## Where it stays untyped

- The app or a gem defines one of these names itself, at the boot or in a text that runs later.
- The app boots with no default time zone: `ago` and `since` are untyped.

## What is left out

**`/`.** It gives a number for another Duration and a Duration for a number.

**`ago(time)` and `since(time)`.** They give what the argument's `since` or `advance` gives.

**`megabytes` and the other sizes.** Their bodies multiply by constants of `Numeric`, which the app could give another value. The types of the app's own constants read them (`lib/sigfactory/literal_constants.rb`).

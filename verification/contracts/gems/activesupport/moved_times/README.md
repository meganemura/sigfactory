# Moved times

What a time is after a move: `Time.current + 1.day`, `order.placed_at.beginning_of_day`, `Date.current.next_week`, `Time.current.all_month`.

## What it writes

| Receiver | Methods | Type |
| --- | --- | --- |
| `ActiveSupport::TimeWithZone` | `+`, `since`, `in`, `ago`, `advance` | `(untyped) -> ::ActiveSupport::TimeWithZone` |
| `Time` | `change`, `advance`, `since`, `in`, `ago`, the beginning, the middle, and the end of a day, an hour, and a minute, `next_day`, `prev_day`, and the same of a month and a year | `::Time` |
| `Time` | `seconds_since_midnight`, `seconds_until_end_of_day` | `::Float`, `::Integer` |
| `Time` and `Date`, which mix in `DateAndTime::Calculations` | `tomorrow`, `yesterday`, the beginning and the end of a week, a month, a quarter, and a year, `monday`, `sunday`, and each move to the next or the last of them | `::Time` on a Time, `::Date` on a Date |
| the same | `days_ago`, `days_since`, and the same of weeks, months, and years | the same for an Integer, `untyped` for any other argument |
| the same | `all_week`, `all_month`, `all_quarter`, `all_year` | `::Range[::Time]` or `::Range[::Date]` |
| the same | `all_day` | `::Range[untyped]` |
| the same | `quarter`, `on_weekend?`, `on_weekday?` | `::Integer`, `bool` |
| `DateAndTime::Zones`, which `Time`, `Date`, and `DateTime` mix in, and `ActiveSupport::TimeWithZone` | `in_time_zone` with no argument, a String, or an `ActiveSupport::TimeZone` | `::ActiveSupport::TimeWithZone` |
| `ActiveSupport::TimeWithZone` | each of the names above that it does not define | a time in the zone, a Range of them, or the plain type |

`zoned_reads` beside this folder types `-` and `change` of a time in the zone.

## Why each body gives that

- `+` of a zoned time adds to its Time in UTC, and puts the result in its zone. A length of days, months, or years goes through `method_missing`.
- `method_missing` sends a name to the Time that the object holds. `wrap_with_time_zone` makes a zoned time of what acts like a time, a Range of them of a Range, and gives any other value as it is.
- Each move of a Time ends in `change`, which makes a Time, or in `since`, which is Ruby's own `+`.
- Each move of the calendar ends in `change` or `advance` of self. Those of Time make a Time, those of Date make a Date, and those of DateTime make a DateTime, which is a Date.

## Why the type names the class and not `self`

`change` of a class below Time gives a plain Time, and `change` of one below Date a plain Date. A type of `self` would say that the object keeps its class. rubyzip has such a class, `Zip::DOSTime`. So the contract types the method that Time and Date each inherit (`answered_by`), and a class below them reads that type, which holds for it too.
That holds only while such a class answers no move itself. So every type here stands where no class below them in the booted app does, and where no text of the app makes such a class: one in `lib/` may be loaded after the boot.

## What it leaves out

**A Date as a time.** `Date#beginning_of_day` and `Date#since` give a time in the zone, but a DateTime is a Date too and gives a DateTime. For the same reason `all_day` says nothing of its ends.

**A count that is no Integer.** `Date.current.days_since(1.hour)` is a time and no date.

**`Time#+` and `Date#+`.** Ruby's own signatures declare them and know nothing of a Duration (`lib/sigfactory/duration_sums.rb`).

**What a zoned time sends to a method in C.** `round`, `floor`, `ceil`, and `monday?` stay untyped.

## Where it stays untyped

- A class of the app or of a gem inherits from `ActiveSupport::TimeWithZone` (the gate `zoned_times`).
- A class below Time or Date in the booted app answers a move, or a method that a move calls, itself, or a text of the app makes a class below one of them (the same gate).
- The signatures give a class below Time or Date a method of the same name.
- The app boots with no default time zone: `in_time_zone` stays untyped. It does so for an argument that may be nil too, which gives a plain time.
- The app or a gem defines one of these names, or one that its body calls, on one of the classes.

## Taken for granted

Each ActiveSupport::TimeWithZone used for a move must hold a time zone.
The contract checks for writes to `@time_zone` alongside `@time` and `@utc`.
Construction still requires a premise. With a supplied period, Rails 8.1.4.1
can read and print a value with no zone. Adding seconds then gives a plain Time.

```ruby
utc = Time.utc(2025, 1, 1)
period = ActiveSupport::TimeZone["Tokyo"].period_for_utc(utc)
value = ActiveSupport::TimeWithZone.new(utc, nil, nil, period)
value.to_s
(value + 1).class # Time
```

# Zoned reads

What the methods of a time in the app's zone give: `created_at.strftime("%F")`, `story.created_at.month`, `expires_at.past?`.

A column of a time has the type `ActiveSupport::TimeWithZone`, and so does `Time.current`.
Before this contract, every method of it but `blank?`, `present?`, and what Comparable gives was untyped.

## What it writes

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
| `change` | `(untyped options) -> ::ActiveSupport::TimeWithZone` |
| `-` | `(::Time \| ::ActiveSupport::TimeWithZone other) -> (::Float \| ::Rational)`, `::ActiveSupport::TimeWithZone` for a Duration, an Integer, a Float, or a Rational, and `untyped` for any other argument |

The parameters keep the shape of the skeleton, so no call that runs is refused.

## Why each body gives that

Every method reads `utc` or `time`, and both are a `Time`:

- `initialize` makes `@utc` with `Time.utc` from what it is given, or keeps it where it is a `Time` in UTC.
- Where it is given a local time instead, `@time` is kept when it answers `utc?` with true, and made with `Time.utc` when not. So `ActiveSupport::TimeWithZone.new(nil, zone, DateTime.now.new_offset(0))` holds a DateTime. Each method above gives the same class for it, which the conformance reads too.
- `utc` and `time` add an offset to the other one, which gives a Time again.

`change` ends in `self.class.new`, so it gives a zoned time whatever the options are.
`-` asks both times for their Time in UTC and subtracts them with Ruby's own `Time#-`, behind two bodies of Active Support that are read here. A length or a number gives an earlier Time, which the last line puts in the zone again.
`before?` and `after?` are aliases of Comparable's `<` and `>`, which give true or false or raise.
`to_fs` ends in `to_s` of what a formatter gives, in `strftime`, or in `to_s`.

The bodies call methods of Ruby's own: `Time#hour`, `Time#strftime`, `Date#==`.
Active Support puts its own in front of some of them, and those bodies are read here.
No gem's file holds the rest, so each one is a `core:` method of the contract: the booted app says who answers it, and it must be Ruby or the body that the contract read for that method.
A gem can put one of Ruby's own bodies behind another name, as `Time.alias_method :hour, :zone` does, or a block that names no line, as `Time.define_method(:hour, &:zone)` does, and Ruby names no file for either, as for its own.
So the booted app's answer counts as Ruby's own where a Ruby of the same version that loaded nothing else gives the same one, and where the method holds no block.
A compiled extension of a gem that defines such a method in C is not told apart. None of the gems of the four apps below does that.

## Where it stays untyped

- A class inherits from `ActiveSupport::TimeWithZone`, in the booted app or in a text.
- The app or a gem gives a zoned time, `Time`, or `Date` another body for a method that the type stands on: at the boot, which the booted app says, or in a text that runs later. The other methods keep their types: `def hour` on Time takes `hour` alone.
- A text writes `@time` or `@utc` on a zoned time in plain sight: `at.instance_variable_set(:@time, value)`, `@time = value` in a block of `instance_eval` or in a method added to the class, `attr_writer :time` on it. A `@time` that a class of the app's own writes on its objects takes nothing away.
- A text defines such a method under a name that it computes, and spells the name (`%w[hour].each { Time.define_method(_1) { nil } }`). One that hides the name is what [the premise on the values a library holds](../../../../../docs/research/2026-12/22-names-in-sight.md) covers, so `sigfactory assumed` lists each of these types under it.

## What is left out

**`+`, `since`, `in`, `ago`, and `advance`.**
They give a zoned time only where the Time they add to is Ruby's own, and few calls of the four apps gain from them.

**`-` for what is not known to be a time.**
It gives a number for another time, and a zoned time for a number or a duration.
Both checkers take the first overload that fits where they do not know the argument, so `created_at - 1.day` would be a number with the overload for a time in front.
The first overload takes `bot`, a value that does not exist, and gives `untyped`. An argument with no type stops there, and one known to be a time goes on to the second.
The number is a Float, or a Rational where both times hold a DateTime.

**Durations.** `5.minutes`, `1.hour`, and the others stay untyped.
Their class, `ActiveSupport::Duration`, is no Numeric, and Ruby takes one where a signature asks for a Numeric: `sleep 5.seconds`, `http.open_timeout = 7.seconds`, and `Time.now - 1.day` all run, and a checker that knows the class refuses each.
`Duration & Integer` would pass those calls, and it is not true: `is_a?(Integer)` says true, and `case 5.minutes when Integer` does not match.
So `1.hour.ago` is untyped too. A comparison with it is not: `created_at.after?(1.hour.ago)` gives bool whatever stands on the right.

## What it gains

Calls whose result has a type, with inference on, on the main branch of 2026-12-23 with the names in sight, before and after this contract and the gate of `Time.current` ([zone_times](../zone_times/README.md)):

| App | Before | After |
| --- | --- | --- |
| Writebook | 1,233 | 1,261 |
| Lobsters | 4,227 | 4,258 |
| Campfire | 1,209 | 1,209 |
| CodeTriage | 822 | 822 |

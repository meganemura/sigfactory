# What the methods of a zoned time give

The rule on paper types the methods that `ActiveSupport::TimeWithZone` defines itself: `created_at.hour`, `created_at.strftime("%F")`, `Time.current - created_at`. It rests on one thing: the time that such an object holds is a `Time`. These scripts ask Active Support 8.1.4.1 itself.

```bash
bundle exec ruby verification/zoned_reads/ways.rb      # ZONE=America/New_York for another zone
bundle exec ruby verification/zoned_reads/forms.rb
```

Both need a bundle with `activesupport` and `tzinfo`.

## Another way to one that holds a DateTime

`ways.rb` calls every public method of 19 objects (zoned times made in eight ways, a zone, `Time`, `DateTime`, `Date`, a duration, a text) with 32 lists of arguments, DateTimes with and without an offset among them. In Tokyo, UTC, and New York 24,666, 24,674, and 24,657 calls gave a value. None gave or left a zoned time that holds anything but a `Time`, and none of the 42 methods in the table gave another type.

`forms.rb` has the four ways that are left. Each names something:

- `TimeWithZone.new(nil, zone, time)` with a DateTime whose offset is zero. `DateTime.now.utc` is a `Time` in this version, so the example on paper holds a `Time`; `DateTime.now.new_offset(0)` is the one that does not. `created_at.class.new(…)` reaches the class with no name.
- `created_at.method_missing(:to_datetime)`.
- YAML that is written by hand, with a DateTime under `time:`.
- A method of the app or a gem on `Time` that gives a DateTime of offset zero.

## Which types need it

**Only `-` does.** With a DateTime inside, each method of the table still gave the type it names, with 23 lists of arguments. `-` between two such times gives a Rational, and one such time minus a `Time` raises.
So the gates "a text makes such a time", "hands the class to something", and "`Time` has a method of another source" belong to `-` alone. The other methods need only that no class inherits from `TimeWithZone` and that no method they call is replaced.

## Conditions

1. **The methods of `Time` that a body calls are Ruby's and Active Support's own.** `year` is `time.year`, `strftime` ends in `Time#strftime`, `to_date` in `Time#to_date`, `past?` in `Time#past?`. A text or a gem that replaces one, as `Time.prepend(Module.new { def strftime(…) … })` does, changes what the zoned time gives. The paper asks this of `TimeWithZone` alone. Each such name belongs to the premise of its member, and so do `getlocal`, `utc`, `+`, `-`, and the methods of `Date` behind `today?`.
2. **`-` keeps the four gates**, and `x.class.new` with three arguments counts as making one.
3. `Time.current` with a gate of its own is right: its body names `::Time`, `find_zone!` gives a TimeZone or nil, and nil and false fall back to `zone_default`.

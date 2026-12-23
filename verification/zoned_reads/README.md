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

## What the built contract keeps

`replaced.rb` asks the contract as it is built. It has 90 ways an app puts another body behind a method of a zoned time: on `Time`, `Comparable`, `DateAndTime::Calculations`, `Date`, and `TimeWithZone`, by `prepend`, `include`, `define_method`, an alias, a macro, a text of code, a computed name, a class below, an initializer. Ruby calls the method in a booted copy of the shop, and the type that `sigfactory rbs` writes for the same app is held against the class it gives.

```bash
SIGFACTORY=<checkout> SHOP=<booted copy of the shop> EACH=1 ruby verification/zoned_reads/replaced.rb FOLDER
```

Against the contract as it was first built, 77 of the first 82 lose the type. Five keep it and are wrong, all for one reason: the text writes the variable that holds the time.

- `zoned.instance_variable_set(:@time, value)` and `zoned.instance_variable_set(:@utc, value)`
- `@time = value` in a block of `zoned.instance_eval`
- `@time = value` in a method that `TimeWithZone.class_eval` adds
- `TimeWithZone.attr_writer :time`

A gem at the boot has a way of its own. `Time.alias_method :hour, :zone` and `Time.define_method(:sec, Time.instance_method(:zone))` in a gem's file put one of Ruby's own bodies behind another name. Such a method has no source location, so it reads as Ruby's, and `created_at.hour` stays an Integer where Ruby gives `"UTC"`. Ruby knows better: `Time.instance_method(:hour).original_name` is `:zone`. A def, an `attr_reader`, a `prepend`, or an `include` by the gem is seen.

Two more conditions:

4. **No text writes `@time` or `@utc` of a zoned time in plain sight**, asked the way a reader's variable is asked in other contracts: a write on an object, in a text that `TimeWithZone` runs, or a writer macro on it.
5. **A method that counts as Ruby's own has the original name that the conformance saw**: its own, or the alias that Ruby itself made, as `iso8601` for `xmlschema`.

### After the fix

With both conditions built, the five ways lose the type, and so does each reader that a gem's file replaces with one of Ruby's own bodies. Of eight more ways to write `@time` (a module that is included, one that extends, a proc run by `instance_exec`, a multiple write, a def at the top of a file), one is still wrong:

```ruby
class Object
  def shift_it = @time = Struct.new(:year).new(:odd)
end
```

The cause is older than the contract, and every shipped type of a value that a library keeps in a variable has it: `errors`, `request`, `response`, `Time.zone`, `Rails.application`. `Receivers.shared?` says that a write in `Object` lands on no object of a class whose ancestors it does not hold. The same write in `Kernel`, in `Comparable`, or at the top of a file takes the types away. Two classes are above every reader, and two more above every reader on a class's own object:

6. **A write in `Object` or `BasicObject` lands on every reader, and one in `Module` or `Class` on every reader of a class's own object** (`Time.zone`, `Rails.application`).

# May a call on an unknown value take its type from a name that only some classes answer?

## What is unsure

`x.present?` gives a type with nothing known of `x`, because every object answers the name and each body in the booted app is read (`EveryAnswer`).
The same could hold of `x.gsub(a, b)` or `x.start_with?(a)`: few classes define them, and all of those give a String or a bool.
Other objects do not raise, though.
A class that writes `method_missing` answers any name it does not define, and a booted Rails app holds about 70 of them:

```ruby
OpenStruct.new.strip # nil
ActiveSupport::OrderedOptions.new.start_with?("a") # nil
Concurrent::Async::AsyncDelegator.new(job).size # a future, for any name the job answers
```

`x.to_s` has the other trouble: every object answers it, with about 200 bodies in one app, and many give an instance variable whose class no text shows.

## What the code does now

Only the names in `EveryAnswer::NAMES` count.
A call by any other name on a value with no type gives no type.

## Size

With some thirty more names taken as if they always gave the class one expects (`gsub`, `strip`, `to_s`, `join`, `size`, `start_with?`, `include?`, and the like), about 50 more places of Campfire, 28 of Writebook, and 5 of CodeTriage had a type.
One of them was wrong: `count` of a grouped relation gives a Hash.

Measured on 2026-12-25 for two names: with every `to_s` taken as a String, and every `to_i` as an Integer, about 38 more results of methods and 5 more parameters of Campfire had a type, more than half of them in the classes of the views.
Among them are the readers of a request that end in `to_s` (`path`, `fullpath`, `remote_ip`).
How often the feared case is there: the 1,300 gems of 16 apps write `to_s` in 3,427 different ways.
78 of them end, on some way, with an instance variable whose class the text does not show, and 6 give nil on a way that the text shows (`return nil if empty?`).
None of those 6 is in Rails.
So "an object's `to_s` gives a String" would be a premise and no fact, and a wrong one is silent.
This one is the owner's to take or to leave.

## What would settle it

A proof for each `method_missing` that the name goes on to an object of a class that answers it, or that no object of the library is a value there, as `EveryAnswer::APART` holds for the names of today.
A type for where the value comes from (the request, a parsed file, a parameter) settles the same places without it, so that comes first.

# What every value answers, and a value that answers for another class

- `bodies.rb`, run in a booted app, lists each body that may answer `!`, `!=`, `is_a?`, `nil?`, `present?`, `==`, or `to_s` on a value of an unknown class, and each class whose objects have no such method and answer by `method_missing`.
- `other_class_cases.rb` gives a value back after a test of its class, for values whose class says that it is another one. It runs under bin/probe for the type and under `rails runner` for the class.

## What they showed

> The objects that answer by `method_missing` are those of each class that does not answer the name, whether Kernel is among its ancestors or not: ActiveSupport::OptionMerger and the matchers of RSpec undefine Kernel's methods and keep Kernel.

> `in?` answers what `include?` of its argument answers, so `1.in?(one)` is nil where the app's `include?` gives nil.

> After `x.is_a?(Time)` or `Time === x`, x is a Time or an ActiveSupport::TimeWithZone. After `x.is_a?(Integer)`, `kind_of?`, or `instance_of?`, it may be an ActiveSupport::Duration, and after `x.nil?` a Mime::NullType. A test of the class says the class only where no body of the test in the booted app answers for another one. `Integer === x` is Ruby's own and says it.

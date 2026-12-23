# A value that is read again

`uri.host ? uri.host.upcase : ""` is right where both reads give one value. A type or a passed call that stands on it needs that nothing between the two changes the object. Ruby runs each case here, and says which second read gives nil.

- `unwritten_calls.rb` changes the object through a method that Ruby calls and the text does not write.
- `tests_between.rb` has more ways to learn that a value is not nil, and more calls that change it.
- `hidden_nil.rb` asks `sigfactory check`: about 2,000 classes with a reader, something that runs after its test, and a call on the second read. A call on nil that `check` passes is a miss.

## What they showed

A list of calls is not a list of what runs. Ruby calls `to_s` in `"#{one}"`, `to_ary` in `a, b = one`, `to_a` in `[*one]`, `===` in `when one`, `each` in `for`, `coerce` or `to_str` in `"a" + one`, `to_s` and its kin in `format`, `puts`, `String()`, `Array()`, and `const_missing` at a constant.

> Between the two reads, a node that makes Ruby ask an object counts as a call on that object. It changes nothing only where the object is a literal or a value of String, Symbol, Integer, Float, nil, true, or false, as an argument of a method of such a value must be too.

> A call that the checker finds no method for may still run one: the app gives a class of Ruby's a method by `define_method`, `alias`, or `alias_method`. Its name counts as one of the app's where any text gives it as something other than a call.

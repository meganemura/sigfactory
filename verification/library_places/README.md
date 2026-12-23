# What a method of Ruby takes at a place

A parameter that a body hands to a method of Ruby (`Array(x)`, `File.join(dir, x)`) has the type that the method takes there, where every value that is not of that type raises. Such a type is a row: a method, a place, and a type. The rule on paper observes each row by calling the method with a short list of values. `asked.rb` asks how short the list may be.

```bash
bundle exec ruby -W0 verification/library_places/asked.rb String Array Kernel
```

For each core method and each place it calls the method in two ways. `few` holds the other arguments at one value, three receivers, and a fixed list of values. `more` takes every state of the other arguments, a block and none, more receivers, and values made from what the first ones were asked for: a value that answers `to_r`, `coerce`, or `begin` because the method called it. It prints each place where `few` finds nothing that runs outside the declared type, and `more` does.

On Ruby 3.4.10, with the signatures of rbs 4.2.0:

| classes | places | held by `few` | wrong by `few` |
| --- | --- | --- | --- |
| String | 232 | 200 | 3 |
| Symbol, Regexp | 62 | 53 | 1 |
| Integer, Float, Rational, Complex, Range | 209 | 159 | 5 |
| Array, Hash, Set, Struct | 385 | 293 | 3 |
| MatchData, Time, IO, File, Dir, Process, Math, Kernel and others | 458 | 257 | 0 |

So a short list is right for 950 of 962 places. The 12 are of two kinds. A method without its block returns an Enumerator and reads no argument (`5.upto(nil)`, `[1].cycle(false)`, `5.step(1, nil)`). And another argument ends the call before the place is read (`"".rindex(nil, -1)`, `"abc".end_with?("", nil)`).
No place is wrong only by the kind of value: whatever ran outside the type also ran for `nil`, `false`, a number, or a text.

## Conditions for a row

1. **It names the shape of the call**: how many arguments, which keywords, and whether there is a block. A body whose call has another shape, or a splat, has no row. A splat behind the place is no harm.
2. **It is observed in every state of the other arguments**: past the end, empty, nil where the signature lets it, the first one that already decides the answer (`start_with?("a", x)`, `between?(10, x)`, `dig(:gone, x)`), `exception: false`. In a body where the other arguments are not literals, one such state that runs with another value ends the row. So a row holds for the last place that every call reads, or for a state the body writes out.
3. **The receiver is Ruby's own method, in the booted app.** Redefined below the class it is another method. A booted Rails app has that for 60 of 131 methods of String (SafeBuffer), 53 of 110 of Set, 34 of 119 of Hash (HashWithIndifferentAccess, Rack::Headers), 12 of 58 of Time, 4 of 135 of Array, 2 of 72 of Range, and none of Integer, Float, Symbol, and Regexp. Taking them out would lose half of String. Each such def is Ruby, so it can be observed as a row of its own, and a place is right where all rows of the name give the same type. `SafeBuffer#+` takes an Integer, so `String#+` has none, and `HashWithIndifferentAccess#key?` takes any value, as `Hash#key?` does.
4. **The call returns.** `s&.m(x)`, a `rescue` around it, and a branch count as some ways only, as for an interface.
5. **It names the Rubies it was observed on**, and an app on another one has none until it was. `sleep(nil)` runs since 3.3.
6. **A value that answers through `respond_to_missing?`** (SimpleDelegator, ActiveSupport::Duration, Multibyte::Chars) runs and is refused by the type. The callers decide, as they do for an interface: one that gives such a value takes the type away.

A type that is too wide is still true. So a signature's own type stands where observation finds nothing outside it, and nothing has to be shown about the values inside it.

# When can an array predicate return something other than a Boolean?

Run `bundle exec ruby verification/experiments/array_predicates/compare.rb`
from the repository root with the pinned Lean toolchain installed.

In `children.any? { |child| matches?(child) }`, the block may give nil
or a truthy object. The standard Array implementation uses its truth
value and returns a Boolean. A `break` targeting this call returns its
argument directly. For example, the order of the elements matters here.

```ruby
[true, false].any? { |x| break nil unless x; x } # true
[false, true].any? { |x| break nil unless x; x } # nil
```

The model takes a finite list of potential block outcomes in visit order.
An ordinary outcome includes an explicit `next`. An escape represents a
`break` targeting this call. A decisive ordinary result is truthy for
`any?` and falsey for `all?`. The first decisive result or escape stops
the scan. The empty input gives false for `any?` and true for `all?`.

The Lean theorem `exact_result` proves that the result is Boolean exactly
when every escape preceded only by nondecisive ordinary outcomes carries
a Boolean. The corollary `ordinary` needs no bound on the values returned
by a recursive predicate inside the block.

For both methods, the comparison enumerates lists of length zero through
three with four values (nil, false, true, a symbol) and two ways to give
each value. Ruby and Lean agree on the result and number of visits in
1,170 plans. Running each plan again with explicit `next` gives the same
answers. Checking even the skipped escapes would reject 272 Boolean plans.

Applying this result requires evidence for the actual method called and
the block's control flow. The model assumes a finite sequence of outcomes.
It does not establish termination, handle exceptions or returns from an
enclosing method, or infer the target of a nested break.

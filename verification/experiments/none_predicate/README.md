# A Boolean result for Array#none?

A normal truthy yield stops `none?` with false. An ordinary falsey yield
continues, and exhaustion gives true. A `break` returns its payload directly.
For example, `[1].none? { break true }` returns true, while negating the
result of `[1].any? { break true }` gives false.

`none_replay` proves that the existing universal predicate fold gives the
same value and visit count if it negates the truthiness of ordinary yields
and preserves every escape. `none_exact` gives the same Boolean safety
condition as for `any?` on the original trace. Only a break reachable after
zero or more ordinary falsey outcomes needs a Boolean payload.

This model assumes a finite list of potential outcomes, ordinary Array
dispatch and breaks targeting the predicate. It does not prove dispatch,
termination or absence of other exits. The transformation uses a truth test.
Ruby allows overriding the method `!`, so applying that method to an
arbitrary block value can give a different result.

Run from the repository root with the pinned toolchains.

```sh
bundle exec ruby verification/experiments/none_predicate/compare.rb
```

The script checks both Lean files and compares the Lean result and visit
count to Ruby for all 4,681 plans of length zero through four. Each position
either yields or breaks with nil, false, true or a symbol. On Ruby 3.4.10,
`all?` with inverted ordinary truthiness matched throughout. Negating the
final `any?` result differed in 3,100 plans. A separate control exercises an
object overriding `!`.

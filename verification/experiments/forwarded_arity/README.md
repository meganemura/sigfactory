# Positional arity across forwarding

A resolved selector can have more positional arguments than its explicit
parameters suggest. For example, Ruby accepts three positional arguments for
`def target(x, y, ...)`. Prism puts the forwarding parameter in
`keyword_rest`, leaving `rest` empty. Ordinary `**kw` in that same slot
does impose a finite positional maximum in the absence of a positional rest.

`Arity.lean` proves an interval test equivalent to existence of a positional
count that binds. Count positional requirements on both sides of a rest or
optional group. Start with the fixed count after removing any selector consumed
by `send`. With a spread, allow any natural number of extra positional arguments.
The least possible extra count when the test succeeds is the truncated
difference between the required and fixed counts. For a constrained spread,
a negative test still rules out binding, but a positive test may overestimate it.

The comparison fixes the keyword pack before testing each interval. A nonempty
pack adds one positional hash for the ordinary methods without keyword handling
in this sample. It adds zero for `**kw` and `...`. An empty pack adds zero
throughout. If the pack is unknown, consider both possibilities. The proof
assumes these adjusted counts and does not establish Ruby argument conversion,
selector resolution, required keyword validity, or execution of a method body.
The sample excludes explicit named keywords, `**nil`, and legacy keyword flags.

Run from the repository root with the pinned Ruby and Lean toolchains.

```sh
(cd verification/lean && lean -E hasSorry ../experiments/forwarded_arity/Arity.lean)
bundle exec ruby verification/experiments/forwarded_arity/compare.rb
```

The comparison reads Prism parameters and checks Lean results against direct
forwarding and forwarding through `send` for each signature, keyword pack and
positional count from zero through eight. Each spread check searches the suffix
of those calls starting at the fixed count. This covers the least witness for
every successful case because the largest required count is three.
Ruby 3.4.10 matched all 648 calls and 648 spread checks across 18 signatures.

# Can an old baseline recover the number of sites?

One default argument such as `a = 1.missing` can generate two identical
diagnostics. Two separate calls to `1.missing` in the method body can
generate one each. With the same path, diagnostic ID and message, both
histories serialize the same count of two. Even the complete current source
can be identical in the two cases.

Suppose the intended allowance is one per original site. With two current
sites the first history should show one finding and the second should show
none. Rebuilding from the current source would accept both sites in either
case. To distinguish these histories requires independent evidence such as
the original diagnostics with locations or a reproducible original run.

## Scope

For a single eligible key, Lean models the saved count as the number of
original sites plus extra rows. Each site produced at least one row.
Current rows are already counted once per site. Natural subtraction stops
at zero. For every saved count of at least two, even allowing just one
extra row makes exact recovery from the saved and current counts impossible
in general. A known upper bound on extras gives bounds on the visible count.

The Ruby tests supply diagnostics directly to the baseline serializer and
reader. They compare the ordered rows left after applying a baseline over
855 combinations of site, extra and current counts. Equality of diagnostic
values identifies a site in these fixtures only. The tests do not model
checker internals or establish that removing equal rows is always safe.

From the repository root run

```sh
(cd verification/lean && lean ../experiments/baseline_counts/Counts.lean)
bundle exec ruby verification/experiments/baseline_counts/baseline_test.rb
```

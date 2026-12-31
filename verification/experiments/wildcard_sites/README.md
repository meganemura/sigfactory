# When a wildcard report changes the next scan

A lookup like `handler.method(:log)` can return a symbol if the receiver
overrides `method`. Converting that symbol to a proc can invoke a method
definer. If a report leaves the name, owner and method kind unconstrained,
a single such report can block every query that checks for a possible
replacement. Diagnostics may still need to list more sites.

## Model

Fix the input program and all facts except whether a wildcard report
exists. The initial scan uses the known selectors. The expanded scan
treats every selector as uncertain. Each scan retains all earlier reports.
The sets produced by the two modes can be arbitrary, even unrelated.

* `decision` characterizes whether any reports exist after one scan.
* `stable_decision` shows that another scan cannot change this answer.
* `stable_sites` shows that after two scans even the set of sites is fixed.

The result depends on the single switch between two fixed scans. It does
not cover a scan that learns individual selector names one at a time,
forgets reports, filters by owner or changes its input between passes.
For instance, a rule adding only the next site on a chain of three can
still change the set on the third pass.

## Reproduce from the repository root

```sh
(cd verification/lean && lean -E hasSorry ../experiments/wildcard_sites/Sites.lean)
bundle exec ruby verification/experiments/wildcard_sites/compare.rb
```

The Ruby check exhausts all 4,096 combinations of three sets on four
sites. It also executes a synthetic chain in which each of three lookup
names is overridden before use. The last proc replaces a method returning
a string with one returning an integer. All 36 combinations of selector
order and declaration order changed the result.

For this illustration the initial scan reports the first executed site
and the expanded scan reports all three. In 24 layouts the earliest
reported source position changes. These are model inputs and results.
The script does not invoke the production analyzer or verify its cache.

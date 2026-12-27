# Following a value across two operations

Run both checkers from the repository root.

```sh
bundle exec bin/probe test/probes/combined-flows
bundle exec bin/probe --base origin/main test/probes/combined-flows
```

The first command shows existing mismatches. The second shows changes,
including a type that disappeared. A clean comparison alone can hide a
mismatch shared by both revisions.

## What to look for

* In the assertion cases, each expression returns zero. A push changes the
  last element from an integer to a string even when a block argument has
  a different name. The size query leaves the integer in place.
* In the guard cases, the search fails. Both names refer to nil, so the
  safe call skips the exit. Switching which name is guarded preserves
  the result. The independent result is always 2 on this path.

## Adding a case

Start with a typed example and change how the same value reaches a read.
Vary the operation on that value separately. Include a nearby example
whose result is independent of the operation. Run the Ruby expressions
and check their actual values before comparing the generated types.

For each checker, count mismatches, checked values and untyped results
separately. Investigate errors or raised expressions before counting a
case. When a mismatch disappears, check whether the new type holds the
value or the checker has stopped giving a type. Check the independent
result too.

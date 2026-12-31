# When can a missing predicate result count as false?

A shop filter may ask whether any target matches. Safe navigation returns
`nil` for missing targets and an ordinary Array predicate returns `false`
for an empty list. Testing `== true` treats both alike. Testing `!= false`
keeps the unknown case and drops the empty case.

For a fixed observer on these three values, `exact_observer` proves that
replacing missing results with false preserves every observation exactly
when the observer gives the same answer on nil and false. For Boolean
decisions, `exact_visits` extends this criterion to the entire sequence of
decisions through the first stopping decision, inclusive. A singleton
exposes any disagreement. A final aggregate alone may hide a disagreement.

Run from the repository root with Ruby and the project's Lean toolchain.

```sh
ruby verification/experiments/nullable_observations/compare.rb
```

Lean supplies the expected decision traces for all 121 sequences of length
zero through four per method. Ruby runs each sequence twice, before and
after collapsing nil. It checks the visited indices and decisions against
Lean and compares the two Ruby return values. The arrays contain indices,
so find, select and reject return the original elements. Only the block
answers change. any? and find stop on truth, all? on falsity, and select
and reject visit every element.

This assumes standard Array methods, ordinary block returns and a fixed
sequence of answers. It does not justify changing stored values, skipping
effects, assuming standard dispatch for arbitrary receivers or ignoring
a block exit such as break. No production code changes.

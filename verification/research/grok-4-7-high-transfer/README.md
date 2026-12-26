# Attack on transfer

These notes try to break `transfer`, `leak_needs_check`, and
`as_many_checks_as_paths` in the study on the notes branch, and the
sentences of that study's README.

`Transfer.lean` compiles with Lean 4.36.0. `transfer`,
`one_look_is_enough`, and `settled_is_enough` print no axioms.
`leak_needs_check` uses `propext`. `as_many_checks_as_paths` uses
`propext`, `Classical.choice`, and `Quot.sound`. No `sorry`.

The Lean theorems were not broken. The breaks are Ruby worlds the
README treats as closed, and one README sentence that is stronger than
`one_look_is_enough`.

## Unacknowledged: one class in, two classes out

The README says:

> where each value read has one class, one run of the line is enough.

`one_look_is_enough` also needs `determined`. A String always has class
String. `empty?` still returns TrueClass or FalseClass.

`ruby verification/research/grok-4-7-high-transfer/one_class_two_results.rb`

```
[[String, TrueClass], [String, FalseClass]]
[Integer, NilClass]
```

The study already lists nil, `params`, database classes, configuration,
test doubles, and `URI.parse` as failures of `determined`. It does not
list a method whose result class hangs on the value of a String or an
Array. If such a call is marked `determined`, `World.steady` forbids a
world that matches both observations, and `transfer` holds only because
no world of the model fits Ruby.

## Unacknowledged: `is_a?` does not close a way in

The study's START page uses `raise unless user.is_a?(User)` as the
check that makes a type true from there on. A Guest that redefines
`is_a?` still arrives.

`ruby verification/research/grok-4-7-high-transfer/is_a_check.rb`

```
arrived=GuestT is_a_User=true
```

The Lean `checks` predicate asks the type `T`, not Ruby's `is_a?`.

## Admitted: the list of ways in

The README trusts that the list of ways in is complete for a Ruby
text. `method_missing` is a way in that a graph of names can miss.
That omission is admitted as trust, and ALREADY-TRIED.md already says
`method_missing` and nil break "a call as a check of its receiver".

## Tried, and the theorems stood

- Shop `Fresh` is inhabited: class 9 is outside the shop types.
- `as_many_checks_as_paths` needs disjoint leak paths; the proof of
  `hits` was not broken.
- A circle of settled places is handled by induction on `Arrives`,
  which cannot be built from a cycle with no base way in. A Ruby
  recursion that never returns produces no value, so this did not
  give a counterexample.

## Not tried

- Rebuilding the study's graphs. The recordings of the test runs are
  not in the folder.
- A Rails boot of the four applications for these transfer programs.

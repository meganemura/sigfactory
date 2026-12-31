# Early returns as nested branches

A method starts with zero or more guards, each returning immediately on
one truth value, followed by one final expression. Read a bare return as
a successful nil action. Read the test as the Ruby truth value of its
result, without calling a user-defined negation method.

In `Guards.lean`, each action takes state and returns a value or error
together with the updated state. State can include an evaluation trace.
The statement interpreter explicitly distinguishes fallthrough from an
exit. The theorem `lower` proves equality with a right fold of conditional
expressions for arbitrary finite lists, including state changes on errors.
The theorem `covered` transfers any common result predicate from every
answer and the tail to every successful method result. A type union can
supply that predicate. The premise covers all input states of each arm.

The model assumes a completed action with one of those two outcomes.
It leaves binding, nonlocal control, divergence and the implementation of
each action to separate checks. It works on resolved expressions. Moving
Ruby source text can change how local names are parsed.

The replay compares an actual three-guard Ruby method with a folded
interpreter. Six actions independently choose nil, false, true, zero or
an exception. All 15,625 plans agree on result or failure and trace.

The Prism scan on ddc4bde0d counts 8,815 definitions in lib, 1,573 with a
leading return guard and 452 with exactly one statement after the maximal
guard sequence. Requiring zero or one return argument and excluding the
node kinds listed in measure.rb leaves 170 candidates. Of these, 26 have
a bare return, 88 use unless and 39 have multiple guards. Groups overlap.
All 170 have a preceding inline signature comment. Only two such lines
end in an explicit untyped return. This text check does not parse RBS or
measure what a proof could derive without those annotations.
These syntactic counts establish neither action coverage nor new types.

Run from the repository root.

```sh
(cd verification/lean && lean -E hasSorry ../experiments/early_returns/Guards.lean)
ruby verification/experiments/early_returns/replay.rb
bundle exec ruby verification/experiments/early_returns/measure.rb
```

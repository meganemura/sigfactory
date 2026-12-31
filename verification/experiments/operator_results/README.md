# Result types of operator assignments

In `@amount **= -1` with an initial integer 2, Ruby stores the rational
1/2. In `@flag |= 7` with an initial nil, Ruby stores true. A union of
the initial and right operand types misses both results.

Operator.lean models a pure slot read followed by evaluation of the right
operand, operator dispatch and a write. Each stage can change state and
exit abruptly. The left operand is captured before evaluating the right
operand. The safe theorem requires a state invariant, separate contracts
for both operands, a result contract for the selected operator and a
successful store that returns and retains its argument. The invariant
must survive errors too. This theorem assumes the dispatch contract.
It does not prove Ruby's built-in implementations or certify a translator.

## Reproduction

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/operator_results/Operator.lean)
    bundle exec ruby verification/experiments/operator_results/measure.rb

The script generates a single class with distinct slots, one update and
one reader per case. Each observation starts on a fresh instance and
reads after one successful update. The script compares the field and
reader queries of the Lean checker to Ruby, then repeats with explicit
operator calls. It checks that both Ruby spellings give the same outcomes.
The reported queries use the verification checker directly. They do not
measure the shipped signature generator.

At a4aaf949b the 172 cases included nine division, remainder or power
errors. Of 163 successful cases, both field and reader queries covered
148 observed results and missed the same 15. These were two rationals,
one complex value and twelve booleans from nil or absent slots. Explicit
calls left all 163 undecided. The script prints these measurements so a
future improvement can change them.

The separate candidate checks only successful built-in integer operations
other than exponentiation in this grammar, and logical operators on nil
or booleans. It predicts the result of this one update. A field invariant
would also need to cover the initial state and all other writes.

| Reader query on compound syntax | Candidate agrees with Ruby | Candidate defers |
| --- | ---: | ---: |
| Covers observed value | 136 | 12 |
| Misses observed value | 12 | 3 |

The candidate recovers the twelve booleans and defers all powers, float
arithmetic and string operations. The controls illustrate custom dispatch
and an operand that changes the slot. No target application is executed.

## Conditional checker run

The third run gives the explicit spelling a site contract for the
operator result under H_checker_site. The contracts come from the
operand grammar before any Ruby observations. They apply to the explicit
call, since the compound translation at this revision retains only the
right operand at that location.

These contracts assume standard built-in dispatch, the indicated left
operand kind, and the absence of interfering writes. The initially
absent logical cases can subsequently read a boolean, which has the
same result contract. The checker receives 156 sites, eight of which
raise in the replay. Among successful updates both queries cover 148
observations and defer 15, with no observed misses. This measures how
a premise propagates through the checker. It does not establish the
premise for general programs.

## Repeated writes

The repeated theorem lifts preservation of a common state invariant to
finite sequences of actions, stopping at the first error. The final
read must satisfy its predicate in every state meeting the invariant.

    bundle exec ruby verification/experiments/operator_results/scan.rb

The scan groups instance variable writes by file, enclosing class or
module body and variable name. At a4aaf949b, 19 of 29 operator writes
add or subtract an integer literal inside a method with no explicit
receiver. Six groups containing 13 of these steps have at least one
other write, with every other write a plain integer literal assignment
inside initialize. This only identifies candidates for an integer
invariant. It cannot establish initialization order, resolve dynamic
writes, or account for inheritance, reopened classes and changes of
receiver inside blocks.

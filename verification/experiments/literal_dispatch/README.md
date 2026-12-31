# Literal results at dispatch

A method returning a literal can share a file with a block that writes an
instance variable. The ordinary result checker considers hypotheses for
the entire program. This experiment isolates what is needed at entry to
the selected method body.

The Lean check covers every definition of the requested name in the
reachable owners. Different literals can contribute different union
members. Given an actual lookup in that region and an exact method table
there at entry, the selected expression is one of those literals. Its
evaluation supplies the value type directly. No hypothesis about the
effects of unrelated library calls occurs in the theorem.

This shifts work to dispatch. The theorem does not establish reachability,
table exactness, translation fidelity or the existence of a method. The
Ruby screen requires a nonempty set, unwraps singleton sequences as the
plan reader does and accepts only five primitive tags. The replay changes
a plan to exercise multiple owners, then checks real Ruby examples of a
missing subclass, a stale table and a return inside interpolation.

## Inventory

Run from the repository root with a built CoreRuby module on LEAN_PATH.

    (cd verification/lean && lean -E hasSorry ../experiments/literal_dispatch/Literal.lean)
    bundle exec ruby verification/experiments/literal_dispatch/replay.rb
    bundle exec ruby verification/experiments/literal_dispatch/measure.rb

At 07a9864e1 each library file is translated separately with the three
named hypotheses in the script. Only existing result queries are counted.

| Program | Files | Queries | Candidates | Typed by ordinary Lean checker |
| --- | ---: | ---: | ---: | ---: |
| No havoc | 307 | 2543 | 9 | 9 |
| Contains havoc | 76 | 2838 | 18 | 0 |

No candidate had multiple matching definitions. The source inventory
groups definitions by name within a file, without resolving owners.
Among the 18 candidates, 12 names had only interpolated string bodies,
three had only simple literals and three were ambiguous. Interpolation
may execute code. A literal in the model alone cannot certify the Ruby
source. These counts measure screening opportunities, with no claim of
additional safe signatures. No production guard is relaxed.

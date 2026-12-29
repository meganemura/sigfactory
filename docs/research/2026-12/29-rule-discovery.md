# Discovering conditional chain rules

## 1. Can we recover map followed by join?

Base 45f3a80f4. Run from verification/experiments/rulefinder with Ruby 4.1 and Lean 4.36.

```sh
ruby shop.rb
ruby search.rb > /tmp/Generated.lean && diff Rules.lean /tmp/Generated.lean && lean Rules.lean
```

Recovered under conditions. For ordinary explicit calls with lexical context fixed, no arguments and a literal block on map or select only, assume the actual source implements the indicated array contract and actual sink implements its contract on that intermediate array. These include dispatch, refinements and mutations at each call. Consider normal returns only. Ordinary excludes a break replacing the producer result. Shop checks 18 calls plus three adverse probes and one empty control separately from search. Names isolates a changed sink directly.

The human supplied three independent producer contracts (two yielding, one blockless) and two sink contracts with distinct outputs. The full Cartesian product avoids choosing pairs. Positive conjunctions express simultaneous premises. Four result tags include two distractors. Starting at all true, enumerate shortest consistent conjunctions, challenge on all 16 Boolean worlds per pair and greedily restore true bits while failure persists. Unknown calls can give any tag. Among 96 worlds across six pairs, 16 refinements suffice. For map then join, dropping sink fidelity, source fidelity or ordinary exit independently admits integer 42, including via a one-item break to Shop. Nonemptiness drops out.

Against the explicit pair gates in 850df838a consumers.rb and operations in arrays.rb, (a) 1 known, (b) 5 additional pairs, (c) 5 conditionally proved, (d) unmeasured. The additions are map-length, select-join, select-length, rotate-join and rotate-length. These are instances of one composition principle. No claim of novelty across Ruby typing systems. Lean checks each emitted implication over arbitrary values and predicates without axioms. It does not verify the search, Ruby contracts, syntax recognition or applicability. Can an empty receiver bypass the exit premise?

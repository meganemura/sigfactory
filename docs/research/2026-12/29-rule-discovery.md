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

## 2. Which worlds did positive guards miss?

Run the first commands again and then run the following in the same directory.

```sh
ruby cover.rb > /tmp/Signed.lean && diff Signed.lean /tmp/Signed.lean && lean Signed.lean
```

Allow true, false or omitted uniformly on every feature to detect polarity bias. This control fixes each sink result from its contract and examines 81 cubes per pair. Remove any cube that can lose a literal. The ten surviving guards cover exactly 20 safe pair-worlds versus 16 previously. Each yielding pair gains one world with nonempty false and ordinary false. Both rotate pairs stay unchanged. Lean checks all ten guards without axioms. Counting distinct pairs as before gives (a) 1, (b) 5, (c) 5, (d) unmeasured. Four additional guards do not increase the pair count.

Shop's empty select skips break. An initially empty Restocked inserts tea before super and returns the break object, whose join gives 42. This defeats a shortcut from entry emptiness alone. The source contract must guarantee no yield on the empty path. The next experiment should split that guarantee from ordinary array production and search again with adversarial yielding even at size zero.

## 3. Does entry emptiness suffice with an independent yield contract?

Run `ruby split.rb > /tmp/Split.lean && diff Split.lean /tmp/Split.lean && lean Split.lean` in the same directory. Keep the signed grammar and add one independent bit for skipping the block on empty input, motivated by Restocked. Search 243 cubes per pair. Lifting the previous guards unchanged predicts 40 of 192 pair-worlds. Four fail when empty, potentially abrupt and lacking the skip guarantee. The ten minimal guards cover 36. Lean now quantifies over actual block invocation separately. Ordinary paths need no skip guarantee. No proof establishes which implementations satisfy it. The pair counts remain (a) 1, (b) 5, (c) 5, (d) unmeasured. Next, can a break carrying a known array still support the sink, and does a subclass override defeat that inference?

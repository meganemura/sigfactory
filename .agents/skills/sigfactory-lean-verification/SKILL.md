---
name: sigfactory-lean-verification
description: Verify a Ruby contract in Lean, generalize a proof or check generated RBS against its evidence.
---

## Outcome

Close one gap between a Ruby observation and a theorem. State inputs, failure cases, conclusion and remaining assumptions. Carry the proof and its conformance through review and check the merged result.

## Evidence

`lean verification/lean/Projection.lean` should exit zero. Use `bin/lean-run --check verification/lean/FILE.lean` on changed models and reverse imports. Run the corresponding Ruby tests and conformance.
For proof reuse, compare `set_option pp.all true` with `#check` for every declaration including private theorems under identical module names. Require no statement changes or additional `#print axioms` dependencies.
For generation, run the [Shop smoke and certificate checks](references/evidence.md). Require emitted methods, valid callers accepted, invalid callers rejected and stale evidence refused. Compare like file sets and explain every lost type.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Preserve models during proof refactors. No sorry or new axioms. Tie premises to reviewed bodies and observed dispatch. Separate conditional proofs from finite observations and end-to-end checks.

## Start

Read `docs/goals.md`, `verification/PLAN.md` and `verification/README.md`. Run `lean --version` and record the baseline before changing it.

## Traps

- Cached oleans can hide a broken import. Rebuild both revisions separately.
- A result projection can survive a missing overload. Check shape and keys independently.
- CI checks only part of the proof tree. Include downstream files locally.
- Measure gains after regeneration. The draft checker reads saved signatures, so its diagnostics cannot establish a new coverage count.
- For writer results, compare public_send on the class and the instance. An assignment expression itself yields its right-hand side even when the writer returns a different object.
- For a copied module function, vary a private helper on just one receiver. Matching source locations and visibility checks alone miss different results from the same body.
- When pooling owner evidence, test a known owner beside a missing observation. Flattening empty lists can make those two reports indistinguishable from one successful report.

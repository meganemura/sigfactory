---
name: sigfactory-integration
description: Decide whether a reviewed PR can land and verify the resulting main revision.
---

## Outcome

Give a ready or blocked decision for the current head and record the evidence. When separately authorized to integrate, follow the repository merge policy and verify the resulting tree, CI and follow-up reviews on main.

## Evidence

Compare `gh pr checks NUMBER` with required jobs and `gh pr view NUMBER --json headRefOid,mergeable,reviewDecision,state,mergeCommit`. Require successful checks, satisfied ordering and all required independent verdicts for that exact SHA. After landing confirm `git merge-base --is-ancestor MERGE origin/main` exits zero on a fresh fetch.
Inspect author, patch and the latest verdicts for later holds. Require the CI passed gate and inspect every job. Confirm the expected merge commit and compare coverage on unchanged inputs where applicable.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Never bypass holds, branch protection or permission limits. A handoff is not authorization. Leave blocked work open with the reason and required evidence.

## Start

Read `AGENTS.md`, `CONTRIBUTING.md` and `.github/workflows/ci.yml`. Start with `gh pr list --state open`.

## Traps

- Head changes invalidate old evidence. Recheck the base and overlapping files.
- A queued, skipped or absent check is not a successful run. Inspect the workflow conditions.
- An empty queue is a chance to audit earlier main runs for regressions.

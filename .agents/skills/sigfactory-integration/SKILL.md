---
name: sigfactory-integration
description: Decide whether a reviewed PR can land and verify the resulting main revision.
---

## Outcome

Give a ready or blocked decision for the current head and record the evidence. When separately authorized to integrate, follow the repository merge policy and verify the resulting tree, CI and follow-up reviews on main.

## Evidence

Inspect the author, diff, ordering and latest verdicts for the full head from `gh pr view NUMBER --json headRefOid,mergeable,reviewDecision`. Require all independent clearances for that SHA, no later holds and a successful CI passed gate in `gh pr checks NUMBER`. Account for every job.
For batches, verify each cleared head with `git merge-base --is-ancestor HEAD_SHA BATCH_SHA` (exit zero). After landing, repeat against freshly fetched `origin/main` for the merge and each head. Compare coverage on fixed inputs where applicable.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Never bypass holds, branch protection or permission limits. A handoff is not authorization. Leave blocked work open with the reason and required evidence.

## Start

Read `AGENTS.md`, `CONTRIBUTING.md` and `.github/workflows/ci.yml`. Start with `gh pr list --state open`.

## Traps

- Head changes invalidate evidence. Recheck overlaps and confirm the draft run is registered for the batch head before marking it ready.
- Verify skips. Require the full ready run for that head, never a draft gate or a missing or pending check.
- A green run can use a stale base. Find the tested merge SHA in the checkout log. Compare its tree with the intended result and its first parent with current main. Resolve drift and verify the combined changes before landing.

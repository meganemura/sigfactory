---
name: sigfactory-premises
description: Audit and reduce trust in library bodies and runtime assumptions behind signatures.
---

## Outcome

Classify one group of assumptions by source and evidence. Remove redundant dependencies or narrow unsupported claims. Submit the evidence and verify the outstanding inventory after integration.

## Evidence

`ruby verification/metrics/premises.rb --check` must pass before and after. Compare counts by grade and list every unresolved owner, method, source, reason and next check. Verify changed claims against pinned source and the observing conformance.
For an authorized application inventory, group `bundle exec sigfactory assumed --json` by origin. Assign every ID to verified, independent root, dependency, diagnostic or duplicate. Reconcile application roots plus unverified library roots to the remaining list and test each group in isolation.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). A digest alone cannot justify a claim. Read the diff before recording acceptance. Keep explicit refusals and never raise a ratchet to pass.

## Start

Read `verification/dependencies/method_review.rb`, `verification/metrics/premises.rb` and the relevant contract. Run `ruby verification/dependencies/method_review.rb diff LOCK CACHE` against verified archives.

## Traps

- A version pin does not identify the dispatched body. Check overrides and runtime constants separately.
- A green ratchet permits existing debt. Reconcile the actual records.
- Do not count agreement rows twice or merge on names alone. Trace external inputs into cycles.

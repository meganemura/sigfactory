---
name: sigfactory-type-app
description: Finish typing an application with handwritten RBS and check what each declaration still assumes.
---

## Outcome

Measure the requested coverage on a fixed file set. For whole-app coverage, include results, parameters and instance variables. Tie each handwritten type to callers and returns. Guard or test remaining assumptions and deliver the reviewed declarations with a repeatable baseline.

## Evidence

Run `bundle exec sigfactory check` and the suite on each revision. Require clean results and compare counts and denominators with `bundle exec sigfactory stats --json`. Check drafts together. Review leaks after regenerating the corrected batch. Use the saved leaks from the combined report when available for that revision. Diff leaks by subject and location. Explain new, cleared and remaining rows.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Work in a permitted test copy. Preserve behavior, checks and the original scope. Never count an untyped escape or a skipped file as success. Obtain approval for behavior changes.

## Start

Read the project Steepfile, `config/sigfactory.rb` and `sig/`. Follow the [batch procedure](../../../docs/typing-session.md) and confirm inference is enabled for leaks.

## Traps

- A draft can collide with generated RBS. [Check a temporary copy](../../../docs/typing-a-rails-app.md#check-a-draft-without-regenerating) before the full checks. A clean diff gives no evidence about unseen callers.
- A leak assumes other declarations hold. Inspect circular support and later container writes.
- A one-line assertion must fail for the bad value. Test the boundary and its valid neighbor.
- Empty output without loaded signatures proves nothing. Report verified coverage separately.
- A net gain can hide lost types. Compare typed slots by owner, method and position, accounting for every loss. Pin inputs, lock and unchanged declarations. Keep caches outside the project and record untraceable rows.

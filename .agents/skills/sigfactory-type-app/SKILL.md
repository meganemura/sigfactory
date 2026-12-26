---
name: sigfactory-type-app
description: Finish typing an application with handwritten RBS and check what each declaration still assumes.
---

## Outcome

Reach the requested method coverage on a fixed file set. Tie each handwritten type to callers and returns. Guard or test remaining assumptions and deliver the reviewed declarations with a repeatable baseline.

## Evidence

Compare `bundle exec sigfactory stats --json` before and after `bundle exec sigfactory check`. Confirm the actual numerator and denominator, zero diagnostics and a passing application suite. Run `bundle exec sigfactory assumed --leaks --json` after each correction. Explain residual subjects and evidence per location.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Work in a permitted test copy. Preserve behavior, checks and the original scope. Never count an untyped escape or a skipped file as success. Obtain approval for behavior changes.

## Start

Read the project Steepfile, `config/sigfactory.rb` and `sig/`. Start with `bundle exec sigfactory check` and confirm inference is enabled for leaks.

## Traps

- A leak assumes other declarations hold. Inspect circular support and later container writes.
- A one-line assertion must fail for the bad value. Test the boundary and its valid neighbor.
- Empty output without loaded signatures proves nothing. Report verified coverage separately.
- For repeat measurements keep lock, inputs and handwritten signatures identical. Keep caches outside the project and record every untraceable row.
- A draft can collide with generated RBS. [Check a temporary copy](../../../docs/typing-a-rails-app.md#check-a-draft-without-regenerating) before the full checks. A clean diff gives no evidence about unseen callers.

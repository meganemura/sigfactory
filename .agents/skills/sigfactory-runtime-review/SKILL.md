---
name: sigfactory-runtime-review
description: Check whether a merged change introduced real signature failures under sigtap.
---

## Outcome

Resolve a runtime review against the merge and its first parent. Document a justified skip, a clean comparison or a reproducible new violation for a forward fix and recheck.

## Evidence

`git diff --stat BASE HEAD -- lib` empty permits a skip after checking generation inputs. Otherwise regenerate each side and compare complete matching suites with `sigtap diff tap-BASE tap-NEW`. Require zero unexplained new findings before closing.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Only authorized test copies. Use separate outputs, identical locks and suite settings. Return a blocked claim with method, call site and failing shape. Keep it open through the fix. Never mark an incomplete comparison clean.

## Start

Read `AGENTS.md`, the sigtap README and `.agents/skills/README.md`. For queued reviews run `ruby bin/queue runtime next --claim --as NAME`. See [field notes](references/cases.md) for examples.

## Traps

- Use the first parent, even when the PR base has advanced.
- For instance variables pass `--ivars` to both runs only. Distinguish modeled from refuted writes.

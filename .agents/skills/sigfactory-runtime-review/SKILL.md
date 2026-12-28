---
name: sigfactory-runtime-review
description: Check whether a merged change introduced real signature failures under sigtap.
---

## Outcome

Resolve a runtime review with a comparison of the merge and its first parent or with shared evidence from one CI-green main. Document a justified skip, successful verification, or a reproducible violation for a forward fix and recheck.

## Evidence

For a merge comparison, an empty `git diff --stat BASE HEAD -- lib` permits a skip after checking generation inputs. Otherwise regenerate each side and compare complete matching suites with `sigtap diff tap-BASE tap-NEW`. Require zero unexplained new findings before closing.

### Batch evidence on one main

1. Record one CI-green main SHA, the approved target pins, and their dependency locks. On separate authorized copies, finish generating signatures for Shop, Writebook, Campfire, CodeTriage, and Lobsters. Run one target at a time. Run its complete suite with the same settings without sigtap, under sigtap normally, and under sigtap with `--ivars`.
2. Investigate each finding. Record the names and causes of failures shared with the uninstrumented run. To count reach when those failures recur, rerun the passing subset. Count coverage from passing tests only. Record monitoring exclusions and group unreached declarations by method kind.
3. For each issue, check whether a finding comes from that merge's rule. Run at least one example it added to `test/probes` or Shop and compare the actual value with a concrete type from the chosen main. When a Shop probe compares a literal, invoke the method in a Shop copy and record the generated declaration it exercised and the value it produced. If its examples are untyped, try a small call in a Shop copy. Record evidence if the rule supplies no type on the chosen main.
4. Close each issue as soon as its rule has no outstanding type violation, its example or absence of a type is verified, and the note includes the SHA, per-target test, call and finding counts, and unreached counts by kind. Use `ruby bin/queue runtime claim NUMBER --as NAME` and `ruby bin/queue runtime done NUMBER --as NAME --note TEXT`. For a real violation, record the reproduction and keep the review open until a CI-green main includes the fix. Regenerate the affected signature on that SHA, rerun the failing call, and record the new signature and actual value.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Only authorized test copies. Use separate outputs, identical locks and suite settings. Return a blocked claim with method, call site and failing shape. Keep it open through the fix. Never mark an incomplete comparison clean.

## Start

Read `AGENTS.md`, the sigtap README and `.agents/skills/README.md`. For queued reviews run `ruby bin/queue runtime next --claim --as NAME`. See [field notes](references/cases.md) for examples.

## Traps

- In a merge comparison, use its first parent even when the PR base has advanced.
- Use `--ivars` on both sides when comparing instance-variable types. Distinguish modeled from refuted writes.

# Skills of this repository

Each folder here holds one skill: a procedure that an agent runs from start to end, written as a `SKILL.md` file with `name` and `description` in its front matter.

| Skill | Use it to |
|---|---|
| [sigfactory-lean-verification](sigfactory-lean-verification/SKILL.md) | infer a Ruby or Rails contract, write a Lean model, measure generated RBS |
| [sigfactory-ci-speed](sigfactory-ci-speed/SKILL.md) | make CI, the test suite, or `sigfactory rbs` faster with the same results |
| [sigfactory-rails-contracts](sigfactory-rails-contracts/SKILL.md) | audit or repair a shipped library contract |
| [sigfactory-allowlist-rule](sigfactory-allowlist-rule/SKILL.md) | audit or narrow a switched application rule |
| [sigfactory-soundness-hunt](sigfactory-soundness-hunt/SKILL.md) | find run-time values that a type sigfactory writes does not hold, and keep each as a case in `test/probes/` |
| [sigfactory-runtime-review](sigfactory-runtime-review/SKILL.md) | check with sigtap that the types a merged change writes for a Rails app hold while its suite runs |
| [sigfactory-verdict](sigfactory-verdict/SKILL.md) | Decide CLEAR or HOLD for a change at an exact SHA, as an agent that its maker starts and that did not write it. |
| [sigfactory-type-app](sigfactory-type-app/SKILL.md) | Type a Rails app in 30 minutes and verify whole-app coverage, leaks and tests. |
| [sigfactory-premises](sigfactory-premises/SKILL.md) | Reduce unsupported trust and reconcile the remaining ledger with pinned evidence. |
| [sigfactory-integration](sigfactory-integration/SKILL.md) | Check ordering, exact-head reviews and CI. Leave integration to an authorized maintainer and verify main afterward. |
| [sigfactory-learning-pages](sigfactory-learning-pages/SKILL.md) | Align both languages with shipped behavior and verify the built site and published links. |

Use the [goal and scheduled prompts](../../docs/software_factory.md) to delegate a role.

## Why here, and in this form

- `.agents/skills/` is the folder that several coding agents read for the skills of a repository: Codex reads it, and Grok Build reads it beside `.grok/skills/` and `.claude/skills/`.
  `.claude/skills` is a link to this folder, so Claude Code reads the same files.
  One copy means one text to improve.
- `SKILL.md` with `name` and `description` is the form those agents share.
  An agent that reads no skills at all still finds them from the table in `AGENTS.md`.
- A skill holds a procedure and what earlier runs learned.
  The rules of the repository stay in `AGENTS.md`, and a skill links to them in place of a copy, so the two do not drift.

## Work a queue

A skill whose work comes as items names its queue of `bin/queue`, such as `soundness`, `contract`, or `rule`, and runs in a loop: take the next item, hold it, do the work, end the hold, and take the next one, until the queue is empty. An exit of 3 from `next` means nothing is free. Use `bin/queue QUEUE done NUMBER --as NAME --pr N` to retain a claim through review, or `bin/queue QUEUE release NUMBER --as NAME --note TEXT` to return blocked work. Keep one open pull request at a time: put each item's work on it as its own commits, list every issue it closes in its description (`Closes #N`), and open the next pull request only after it merges. If a command exits 4, the token may not write the claim comment or open the issue: stop and tell your user what it printed. Never work on an item without a claim that succeeded. The hold keeps two agents off one item, and an item given back with a note lets the next agent go on from there.

Check that the item is still open, renew the claim before it expires and verify closure. For a completed review without a PR, use `bin/queue QUEUE done NUMBER --as NAME --note TEXT` only with the evidence for that item.

## Keep a skill current

Correct a broken command or stale path in the work that found it.
For other feedback, keep three lines in the work record, or in a public GitHub issue when authorized and safe to share.

1. Name the skill and where the run stalled or went wrong.
2. Identify the missing evidence or guidance.
3. Quote the unnecessary line, if any.

Batch edits after two matching reports or one incorrect result. Remove advice twice found unnecessary.
Replace as much as you add. Test the same task with fresh agents before and after and record attempts, outcomes and blockers.
Add a skill only after three repetitions of a continuing job that repository rules and command help do not cover.
Keep the English body near or below 60 lines, covering the outcome, evidence, constraints, starting points and at most five traps.
Move examples into references. Use invented examples and omit private context.

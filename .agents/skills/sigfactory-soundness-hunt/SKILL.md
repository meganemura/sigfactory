---
name: sigfactory-soundness-hunt
description: Reproduce and repair a type that excludes a real Ruby value, or investigate a soundness queue item.
---

## Outcome

Keep a runtime witness as a regression. For assigned repairs, fix the narrowest unsupported premise, get its [verdict](../sigfactory-verdict/SKILL.md) and replay after integration.

## Evidence

`bundle exec bin/probe CASES.rb` should reproduce HOLE on base and pass after repair. Check adjacent spellings and a typed positive control. Run `bundle exec bin/test` and quantify lost precision with `bin/typediff BASE.json HEAD.json`. Report scope and untested paths. Give the author the case file, source, emitted type and runtime value for a forward fix.
Recheck crashes, annotations and returns on both checkers. Compare a valid caller and a typo with `sigfactory check --no-baseline` on both revisions. Report diagnostics lost to `untyped`.
Before the verdict, vary one matching [regression](references/cases.md#checks-to-repeat-after-a-repair) and retain its control.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Separate hunt-only findings from authorized corrections. Keep cases under `test/probes/`. Never suppress a mismatch or broaden inference to recover a count.

## Start

Read `test/probes/README.md`, `bin/probe` and the changed module. For queue work run `ruby bin/queue soundness next --claim --as NAME`.

## Traps

- Excluded vendor code can still call a private method. Compare a dormant control with direct `load`, a Kernel alias and dynamic `send` or `public_send`. Try nested arrays in both `File.join` and `Array#join`. Include `./` and unknown paths. Exclude only proven unreachable callers.
- Shadow constants in the lexical scope of the value and the block separately. Compare normal lookup with parallel assignment, `const_set` and autoload.
- Mix a valid yield with a bad `block.call` or `each(&block)`. Check the reported subject and offending line against a valid control, including defaults and aliases.
- A missed matcher alone does not demonstrate an emitted wrong type. Record signature and actual value separately.
- Use distinct local `SIGFACTORY_PROBE_CACHE` directories for nested copies. Git can identify both as the parent.
- A bare Value in a decision can be a method variable. Check a non-integer parameter and a writer result separately. An unknown binding establishes neither a mismatch nor a passing value.

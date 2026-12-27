---
name: sigfactory-soundness-hunt
description: Reproduce and repair a type that excludes a real Ruby value, or investigate a soundness queue item.
---

## Outcome

Keep a runtime witness as a regression. For assigned repairs, fix the narrowest unsupported premise, obtain independent review and replay after integration.

## Evidence

`bundle exec bin/probe CASES.rb` should reproduce HOLE on base and pass after repair. Check adjacent spellings and a typed positive control. Run `bundle exec bin/test` and quantify lost precision with `bin/typediff BASE.json HEAD.json`. Report scope and untested paths. Give the author the case file, source, emitted type and runtime value for a forward fix.
Recheck crashes, annotations and returns on both checkers. Compare a valid caller and a typo with `sigfactory check --no-baseline` on both revisions. Report diagnostics lost to `untyped`.
Before independent review, vary one matching [regression](references/cases.md#checks-to-repeat-after-a-repair) and retain its control.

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
- For a shadowed constant, checking parentheses around the whole path can miss an inner lookup.
  Try `File::Stat`, `(File)::Stat` and `(File::Stat)` under a prepend, each with an absolute control.
  Compare the actual class and a caller such as `read(value)&.size` against the generated result.
- A diagnostic line and variable name can identify several writes. Put two owners or both receiver kinds on one line.
  Reverse them and put a multibyte character before the target. Only the matching owner, receiver and character column should count.
  Check ordinary, compound and destructured writes against the checker's assignment hints.
- A valid index proves the slot exists, not that its value is non-nil. Pair `[1].dup[0]` with `[[1].pop(0).first].dup[0]`.
  Check each runtime result against its own draft diagnostic before and after a change.
  A drop in total reviews can conceal newly missed nil values.

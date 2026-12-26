---
name: sigfactory-soundness-hunt
description: Reproduce and repair a type that excludes a real Ruby value, or investigate a soundness queue item.
---

## Outcome

Trace one suspect type to a runtime witness. Preserve a regression, fix the narrowest unsupported premise when assigned to repair it, obtain independent review and replay after integration.

## Evidence

`bundle exec bin/probe CASES.rb` should reproduce HOLE on base and pass after repair. Check adjacent spellings and a typed positive control. Run `bundle exec bin/test` and quantify lost precision with `bin/typediff BASE.json HEAD.json`. Report scope and untested paths. Give the author the case file, source, emitted type and runtime value for a forward fix.
For crashes, preserve the failing command and require normal completion on both checkers. Check annotations as well as returns. For leak repairs compare subject and location against a valid control, add a regression and request independent judgment.

## Checks to repeat after a repair

- Template definitions: split a method name across an output tag (`:rai<%= 's' %>e`) after a conditional `raise` tag, generate signatures before rendering, then load the rendered Ruby and check whether a method typed `bot` returns.
- Markup detection: repeat that check with `<<NOTE`, `<<-NOTE` and `<<~NOTE` as the first printed token. All three can open Ruby heredocs. Keep a plain HTML page as a control.
- Generated files: load a file from the current directory when a model has the same basename. Try both a bare name and an explicit relative path, then rename the generated file as a control.
- Native writers: use a non-ASCII class name and load a compatible extension after lookup. Put a harmless sibling in the current Ruby directory, then compare the inferred reader with the actual value before and after the write.
- Factory results: shadow an unqualified target constant inside the factory class with `Array`. Compare the returned class with the signature and verify that the contract is withdrawn even when the original constructor is unchanged.
- Session helpers: put a same-named provider constant in a module included by the helper. Use parallel assignment and check both the booted lookup and the source scan for later writes.
- Guard advice: use a zero-argument method that returns a string once and an integer next. Count evaluations and repeat with a local definition of `raise` that returns nil.
- Multiline repairs: apply the suggested guard to both literal and interpolated heredocs passed to `JSON.parse`. Parse and run the edited method to catch missing terminators and guards swallowed by the string.
- Rename detection: rename an endless method returning a heredoc, then change only the text before the terminator. Check that the second edit reports the new violation even if the inferred class stays the same.
- Dispatch advice: compare `public_send` with the suggested direct call after overriding it via `alias`, multiline `alias_method`, `send(:alias_method, ...)` or `define_method`. Also try a `BasicObject` receiver whose `method_missing` returns 42 while the target returns a string.
- Reopened receivers: create the class with `Class.new(BasicObject)` or in a conditional before reopening it without a superclass. Check that the rewrite preserves the original dispatch result.
- Boot recording: compare a same-process `exec` with a child started by `system` or `spawn`. The recorder must survive the first and leave a child's minimal model stub alone.
- Runtime upgrades: run the same comparison on each supported Ruby with a cold cache. Try replacing `NilClass#==` before the scan and pass integers, flags and nil to an ioctl accepting those values.
- Truth tests: let a missing constant trigger a callback before the first argument is read. Capture the frame with `binding`, `send(:binding)` and an external `TracePoint` on method entry, then reset the local to nil.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Separate hunt-only findings from authorized corrections. Keep cases under `test/probes/`. Never suppress a mismatch or broaden inference to recover a count.

## Start

Read `test/probes/README.md`, `bin/probe` and the changed module. For queue work run `ruby bin/queue soundness next --claim --as NAME`. See [field notes](references/cases.md) for examples.

## Shared tuples

When a guard tracks changes to a tuple inside an array, repeat the probe with parallel assignment. Slice the outer array and shift the inner tuple through the slice. Compare with a direct shift, a single assignment and a read-only slice. Use distinct element classes so the change is visible in the result.

## Traps

- A missed matcher alone does not demonstrate an emitted wrong type. Record signature and actual value separately.
- Use distinct local `SIGFACTORY_PROBE_CACHE` directories for nested copies. Git can identify both as the parent.

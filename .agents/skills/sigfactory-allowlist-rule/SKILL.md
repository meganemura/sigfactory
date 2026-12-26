---
name: sigfactory-allowlist-rule
description: Audit or narrow a switched rule for application code when a caller bypasses its premises.
---

## Outcome

Resolve a rule queue item with a witness for each allowed shape and a conservative fallback. Submit the regression and correction together and verify the merged default and switched outputs.

## Evidence

Run `bundle exec bin/probe CASES.rb` with the switch off and on. Require no new HOLE and preserve the positive control. Quantify changed slots with `bin/typediff OFF/.sigfactory/results.json ON/.sigfactory/results.json`.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Allow only shapes proved across all entry paths. No expansion for coverage. Unknown dispatch stays untyped with a reason. Keep experimental switches default off. Obtain independent review before integration.

## Start

Read `docs/goals.md`, `test/probes/README.md` and the relevant pure module. For assigned queue work use `ruby bin/queue rule next --claim --as NAME`. See [field notes](references/cases.md) for examples.

## Traps

- Compare shorthand and braced interpolation in separate files. Check the final rule decision as well as its file filter.
- Test runtime writers, callbacks and direct calls separately. A missing dependency edge proves no ordering.

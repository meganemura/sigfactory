---
name: sigfactory-verdict
description: Independently decide CLEAR or HOLD for an exact PR revision, including a leak report or a repaired counterexample.
---

## Outcome

Deliver a decision for one full head SHA against one base. Record hypotheses, cases, controls, actual values, inferred results, configuration and untested areas. Return the minimal witness on HOLD and retest a replacement SHA.
Record the decision with `ruby bin/lane clear SHA --note TEXT` or `hold SHA --note TEXT`, with the full SHA and invented names only: the comment is public. Merging and the follow-up reviews read it there, and a CLEAR replaces the soundness review after the merge, so it must cover what that review would.

## Evidence

`git diff BASE HEAD` defines the scope. Compare `bundle exec bin/probe CASES.rb` on separate revisions. For leaks compare `sigfactory assumed --leaks --json` subjects and locations with observed flows, including false positives. CLEAR requires every required check and a still-typed positive control. HOLD on uncertainty.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Never judge a change you authored or helped design. Read the full diff before the author’s claims. Respect the requested case minimum and application permissions. A verdict neither approves nor merges.

## Start

Read `test/probes/README.md`, `bin/probe` and `test/leaks_test.rb` for leak cases. `ruby bin/lane NUMBER` gives the head and says whether it needs a verdict at all. Skip a light change.

## Traps

- Recheck the original witness, a neighboring case and a control after every fix.
- Match Ruby and switches. Isolate caches and discard generated signatures between revisions.
- Empty leak output may mean no handwritten signatures were loaded.

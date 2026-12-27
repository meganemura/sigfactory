---
name: sigfactory-ci-speed
description: Speed up CI, tests or signature generation without changing results.
---

## Outcome

Identify a measured bottleneck, submit one optimization and verify elapsed time in merged CI. Report a no-change decision when improvements fall within noise.

## Evidence

Time identical commands repeatedly on both revisions. Record Ruby, CPU quota, memory, inputs, cold and warm medians and spread. `diff -ru BEFORE AFTER` must be empty for deterministic outputs. Compare findings and test counts. Require `bundle exec bin/test` and `bundle exec steep check` to pass.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Keep every supported Ruby, test and check. Preserve signatures, results and diagnostics byte for byte. Require soundness review of cache keys. Measure peak memory and elapsed time including setup.

## Start

Inspect `.github/workflows`, `bin/test` and `tmp/test-times.json` if available. Start with `gh run view RUN_ID --log` or `time bundle exec bin/test`. See [field notes](references/cases.md) for examples.

## Traps

- When profiling `assumed --leaks` through `Shop.sigfactory`, sample the forked CLI and the worker inside `Workspace#library_types`.
  A parent profile can measure only the pipe wait. The first method that reads a variable also pays for the whole write index.
  Time `Reading::Writes#index` separately, then compare identical Shop copies in both orders with no concurrent test runs and compare the full JSON byte for byte.
  In one Shop run, 2,217 of 2,220 parent samples were waiting. The child spent 3.36 seconds building the index once.
- Compare pull requests that ran the full and selected suites separately. Count test files, Shop groups, elapsed time to the gate and assigned runner minutes. Include the cost of filling deferred rows in Reviews. Replay the expectation owner and session reader regressions before narrowing checks. Keep the complete main, nightly and release runs.
- Separate cache hits from fresh work. A fast skipped job proves nothing.
- Check scheduled runs for zero jobs. Two of fourteen were cancelled before starting. Keep nightly CI separate from pushes and limit its two large matrices to three concurrent jobs each. One night used 28 runners at once. Replaying the same durations at these limits peaked at ten and took about 72 minutes instead of 23. Compare actual wall time and concurrent runners after rollout.
- Shared cores and duplicated caches can erase parallel gains.
- Count cancelled draft runs as well as completed runs. Sum start-to-finish time only for jobs assigned a runner. A queued job can have a start timestamp without ever running.
- A draft defers the CI workload until ready for review. Check both events on the same commit. A draft must never publish CI passed, even as skipped. Only the ready run may report that required name. Replay both arrival orders.
- In Reviews, compare the end of changes with the start of each probe shard. In one run four matching base artifacts arrived in that gap. Count a late download separately from a cache hit. Only bin/probe knows whether a row matches the case, code, Ruby and switches.
- Count active Reviews shards across pushes. Five pushes once occupied 25 runners for 12 distinct shard numbers. Keep `queue: max` on each shard and bound the group below 100 pending jobs. A single pending slot would discard reviews. Stagger the change of group by three runs per shard. In a replay of 31 pushes the most active predecessor shards crossing a boundary on one push fell from six to two across all starting positions. This measures exposure to duplicate work. Check actual runner time separately. Test late rollouts too. At run 518, reusing group 8 could combine six older jobs and 96 new ones. Give the new series distinct names. Check the workflow with GitHub's workflow parser, since actionlint 1.7.7 predates this syntax.
- When Shop files change, replay Reviews with `--stable-shops` and the same 12 shards. Insert a file in two folders and check that every existing path keeps its shard and every case runs once.
  Count the matching base archives available when each shard starts. A whole-run file count once hid two different shifts affecting 427 and four groups.
- When summing partial reruns, a new job ID can describe an earlier success. Count each (run ID, runner ID, job name, start time) once across attempts.
  In run 52053035016 the same runner and interval appeared under job IDs 160948385832 and 160958390866. Counting every ID added 399.5 runner minutes across that rerun.
- Keep every probe for shared generator changes unless the excluded cases are independently covered before merge. A changed test and one Shop file per topic cannot establish coverage.
  In #1249 that rule missed `environment-reader/own_def_cases.rb`, where a singleton method makes `Rails.env.test?` return 7.
- When indexing diagnostics, compare the exact node object against the scan for each lookup.
  Equal Parser trees can come from different sources. Preserve traversal order within each candidate
  bucket and bind it to the same root and parent map. Reverse the benchmark order too.
- For draft checks, separate capability probes from full checks and time the Ruby work after each document.
  Calls, assignments and results can already share a document. Extra test diagnostics can still ask Steep about overloads.
  Compare stdout, stderr and exit status after each edit, including broken drafts and repairs.
  A test caller passing an array pick needs the original diagnostics to distinguish a new nil refusal.

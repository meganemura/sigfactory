# Measuring refusal conditions

Run these scripts at the repository root under the locked bundle. Keep both
sides on the same source revision and check that the baseline tests pass.
The scripts change no installed library. The patch is an experiment for an
isolated copy only.

```sh
study=verification/experiments/narrowing
bundle exec ruby -Itest "$study/units.rb"
bundle exec ruby "$study/calibrate.rb"
bundle exec ruby "$study/defaults.rb" >before.tsv
# In a separate clean copy of the same revision with defaults.patch applied
bundle exec ruby "$study/defaults.rb" >after.tsv
```

The first command runs two unit suites once per edit. Count assertion
failures separately from errors. The calibration uses synthetic inputs at
the decision boundary and checks Ruby values against those decisions. It
does not exercise the checker. The default study compares omitted arguments
and combinations of omitted and supplied arguments at that same boundary.
Run end-to-end probes separately. A copy under the repository may inherit
the parent's git identity. Give each copy a separate SIGFACTORY_PROBE_CACHE.

For each completed run of sigfactory rbs, in its isolated environment:

```sh
bundle exec ruby "$study/slots.rb" "$project" >slots.json
```

Use the standard app and lib folders and check the reported totals against
the command. Each row identifies the kind, owner or method, slot name, types
and immediate reason if linked. Unlinked slots have no inferred reason.
A refusal count is not a count of recoverable types.

```sh
ruby "$study/rank.rb" first.json second.json
ruby "$study/diff.rb" baseline.json experiment.json
```

The difference lists changed slots for review. An overload change, weakening
or new interface does not by itself demonstrate a more precise type.

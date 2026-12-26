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

## Reproduce the synthetic project

With the baseline bundle active, set BUNDLE_GEMFILE to its absolute Gemfile
path, and use absolute paths for the study, base and experiment directories.
Use a fresh output directory for the sample. Run the generated Ruby only in
that sample directory.

```sh
ruby "$study/sample.rb" "$sample" <before.tsv
cd "$sample"
bundle exec ruby -I"$base/lib" "$base/exe/sigfactory" init
echo 'Sigfactory.infer_types = true' >config/sigfactory.rb
for side in base experiment; do
  root=$base
  if [ "$side" = experiment ]; then root=$experiment; fi
  bundle exec ruby -I"$root/lib" "$root/exe/sigfactory" rbs
  bundle exec ruby "$study/slots.rb" >"$side.json"
done
ruby "$study/diff.rb" base.json experiment.json
bundle exec ruby "$study/sample_check.rb" base.json experiment.json
```

Run bin/probe on neighbor_cases.rb with a separate cache per side. To
compare the default reader on static source, run inventory.rb at the project
root with each version of lib on the load path. Save the JSON locally and
compare the two files with inventory_diff.rb. This measures the direct rule
only. Its count cannot be used as a change in the final signatures.

## Check the premise and compare a static index

Run Lean 4.36 on Defaults.lean. The proof assumes all bindings are covered
by the supplied arguments or the literal default. It does not prove that
the extractor sees every call, or that a later read sees the same value.

Run index.rb with rubydex 0.4.4 in an independent bundle inside the isolated
environment. Pass the local slots JSON as the only argument, from the root
of the matching app with its installed bundle under vendor/bundle. Compare
like-named declarations only in shared namespaces. The reported separation
is a search hint: a block can run with another receiver even where the index
returns a declaration.

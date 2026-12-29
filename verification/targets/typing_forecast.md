# Choosing a batch before a typing trial

Use a successful baseline rename run including tests. Keep the output
private. Use the same source, versions and settings for the later check.
A CI artifact with only summary data cannot replace the full refs needed
for a paired measurement.

```sh
umask 077
ruby verification/targets/typing_forecast.rb "$before/free_refusals.json" 10 typing-list.json > plan.json
ruby -rjson -e 'puts JSON.generate(JSON.parse(File.read("plan.json")).fetch("predictions"))' > predictions.json
```

Use the final JSON from `bin/typing-list` for the same baseline. A name
with even one required source missing from that inventory is counted in
`excluded_by_inventory` and consumes no budget. This includes places that
already have an interface and sources whose spelling cannot be matched.
Omit the third argument to explore all leads, including already typed
positions. The excluded count is then unknown. Matching a gap does not
establish that its source is safe to annotate.

Freeze both files before starting. The budget counts distinct source
descriptions, not minutes or RBS lines. Each step picks the remaining set
of sources with the most newly covered names per source, breaking ties
by smaller set then lexical order. This greedy selection makes no
optimality claim. A name needs all its recorded blockers covered. Skipped
names have an unsupported reason, no usable source or a generated owner.
Names outside the budget may still benefit from other edits.

Use the sources in order to investigate where each receiver lost its
type. Inspect all callers, tests and alternate definitions. A first
declaration found by the checker can hide alternatives. A parameter
label can conflate instance and class methods. Record ambiguous and
unsupported candidates as skipped during the trial and keep the original
forecast. Never guess a class from a method name. Prefer existing evidence
or checks at an input boundary. Do not broaden signatures to clear errors.

Check small drafts with check-hand, then regenerate fully and verify
diagnostics, losses, leaks and tests. Run the rename check in a fresh
folder. Compare predictions.json against the observed gains using the
paired typing impact report. Include misses from unselected sources and
predictions that could not be attempted. Separate results confirmed by
minute 30 from later verification. Compare with the same budget under
the previous selection procedure. A newly allowed rename is a tool
verdict. Confirm it with an actual edit and tests before relying on it.

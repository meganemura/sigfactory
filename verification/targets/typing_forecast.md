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

When an inventory is supplied, look up each selected source in
`evidence`. Each entry includes the original review material (bodies,
possible callers and other leads where available) and only the matching
`gap`. Use its `id` with the original inventory and the usual
`bin/typing-list --next` notes. Do not reorder the inventory. Check
every match if a source points to several positions. Record decisions
only for positions actually inspected. Keep the plan private as it can
include source locations. Without an inventory, evidence is unknown.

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

## Comparing two 30-minute runs

Start independent writers from the same baseline with the same model,
effort, tools, time limit and verification rules. Record the actual model
and effort. Give only the ranked run the plan. Charge selection time to
each run, including any extra baseline work needed for ranking. Record
shared preparation separately. Keep the control blind to the plan until
its edits are frozen.

At minutes 10, 20 and 30 save the edits and the last completed checks.
Record derived, handwritten and hand-dependent positions, losses, new
diagnostics, leaks, assumptions, dropped declarations and wrong / reviewed
samples. Count verified declarations individually. Keep unchecked values
unknown. Verify the frozen edits fully even if this finishes after minute
30, recording elapsed time and both sets of results separately.

For each predicted name, use its original list in `requirements`, including
sources selected in earlier steps. Compare with the positions actually
retained in each snapshot. Record all, some or none matched, or unknown
for ambiguous matches. Track skipped and untouched sources separately
from discarded drafts. Cross-tabulate these groups against rename gains,
unchanged refusals and unknown outcomes. Keep every prediction in the
overall comparison. A retained declaration need not resolve a receiver,
and a gain can come from an unrelated edit.

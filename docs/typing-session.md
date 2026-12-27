# Rails typing command reference

Start with the [Rails typing skill](../.agents/skills/sigfactory-type-app/SKILL.md).
Use these commands as needed in the same shell.

Work from the app root. Use a sigfactory checkout matching the bundle.
The tools in `bin/` below live in that checkout. Keep the report directory
private and outside the app. Reports contain application code.

## Baseline

If you need to rebuild a native extension, first review its build code
and cache the exact locked gem outside the app. In a disposable offline
environment with an isolated gem directory, use `gem pristine NAME -v VERSION`
for one reviewed gem at a time. Omit `--only-missing-extensions`. RubyGems
4.0.20 and 4.1.4 select all gems with missing extensions when that flag
is present, even if you supply a name and version. Check the restored
names against the ones you reviewed.

Start with a disposable offline copy that already [runs sigfactory](../README.md#quick-start).
Begin with no handwritten signatures in the disposable copy. If any are
required to boot, report the dependency and stop. Pin the app revision, Ruby, dependencies, checker and test seed. Prefetch
dependencies and keep gems and caches outside the project. Never copy a
dependency's source into the app. Use the test environment with no secrets.
Run the suite and record failures by name. Record active time separately
from time waiting for commands. Use a single clock for overlapping work.
For example, if you spend six minutes reading callers during a ten-minute
run, record six minutes of work and four minutes of waiting. Keep the
command's ten-minute duration separately. Work from an unchanged copy
while commands run. Keep proposed edits outside the running project.

Read the Steepfile. Include the intended application folders, usually
`check "app", "lib"`, and `signature "sig"`. Use the same scope throughout.
Keep the Steepfile produced for a rename check inside its own output directory.
Enable `Sigfactory.infer_types = true` in `config/sigfactory.rb`.

```sh
export RAILS_ENV=test
tools=/path/to/sigfactory/bin
work=$(mktemp -d)
(time bundle exec sigfactory rbs) > "$work/baseline.log" 2>&1 &
generation=$!
```

Save notes in `$work` while generation runs. When ready, collect the exit
status in the original shell. If it fails, inspect `baseline.log` and stop
before copying any signatures.

```sh
wait "$generation"
```

After a successful exit, keep the app unchanged through these commands.

```sh
cp -R sig "$work/before"
time bundle exec sigfactory check --no-baseline --json > "$work/before.check"
time bundle exec sigfactory stats --json > "$work/before.stats"
time bundle exec ruby "$tools/check-hand" > "$work/before.draft"
time bundle exec ruby "$tools/typing-list" > "$work/list.json"
```

Inspect every command's status. Record the wall time of the full run and
the checks. Look for gem copies in `.sigfactory/results.json`. If a folder
was missed or a cache was counted, correct the setup and start over.
Keep the whole generated tree, including interfaces the drafts may use.
Save an untouched copy of this baseline for comparisons.

For a 95% target, calculate the gap once. With 200 places and 45
untyped, 155 are typed and 35 more are needed to reach 190. Count places,
not lines of RBS. A declaration can fill several places or replace one
that was already typed. Track the remaining gap after each draft comparison.
Report how far you fell short if the evidence runs out.

## Inventory

Keep the private baseline list unchanged. Request one batch at a time.

```sh
touch "$work/notes.jsonl"
bundle exec ruby "$tools/typing-list" --next "$work/list.json" "$work/notes.jsonl"
```

Read the returned bodies, candidate callers and reasons. The batch stays
within one file and stops at eight slots unless a single method needs more.
For each slot you examined, record its returned ID and either a draft with
evidence or a specific obstacle. Replace these example IDs with actual IDs.

```jsonl
{"id":"example-1","draft":"Integer","why":"Both return branches yield integer literals."}
{"id":"example-2","skip":"caller","why":"An indirect caller passes an argument from an unchecked source."}
```

Keep one line per ID in `notes.jsonl`. Choose a skip reason from
`skip_choices`. After checking a batch, update rejected drafts and run
the command again. An empty batch with zero untouched slots ends the pass.
These counts track notes only. Check actual gains separately.

A shared reason may cover several slots only if you
checked it applies to each. Never mark unseen slots blocked to finish a pass.
At each stage and checkpoint, report attempted (drafted plus skipped),
skipped and untouched. Attempted plus untouched must equal the original
untyped count. Before the list exists, report these counts as pending.

The inventory count `counts.untyped` must match `types.untyped` in
`before.stats`. Follow the saved order.
If you already have output from `bundle exec sigfactory untyped --lines --json`
for the baseline, pass that file to `typing-list`. The estimated number of
affected calls is an upper bound. Avoid rerunning `untyped --lines` for
each batch. A changed lockfile can trigger another full computation.

For each method, read the body, the reason inference stopped and the
possible callers. Confirm each receiver. Search separately for indirect
uses, aliases and calls through blocks. Check defaults, early returns,
rescues, unsaved records and every write to an instance variable.
A test can disprove a signature. Values observed in tests cannot justify it.

Keep a note beside each proposed type with the reason it was missing and
the evidence that answers that reason. For example, if the recorded reason
names an untyped argument, follow it to its producer. If another definition
can replace a method, inspect both definitions. Resolve a shared source
once before writing promises for each caller. A successful draft check
does not clear the original reason.

Write declarations under `sig/hand/`. Copy each existing parameter,
keyword, block and result that must survive. Tighten only the position
you can explain. Prefer the interface a caller needs when the class is
unknown. Leave a gap open if you cannot justify a useful type. Never fill
gaps with broad types such as `Object?` just to move the count.

Before copying a generated interface, follow the value past the first
method. For example, a constructor might call only `cart.id` and save
`@cart`. A reader can then expose the same object to code that calls
`cart.items`. A draft promising only `id` may pass against the old reader
signature. After regeneration the reader may lose `items`. Check that
every producer supports both operations and their result types before
writing an interface under `sig/hand/`. Check forwarded arguments and
overridden framework readers in the same way. When the list includes
`possible_readers`, inspect their `possible_callers` too. Look for
inherited and dynamic reads separately.

## Draft checks

```sh
time bundle exec ruby "$tools/check-hand" > "$work/after.draft"
diff -u "$work/before.draft" "$work/after.draft"
```

The checker substitutes drafts in a temporary signature tree and checks
bodies and callers together. Compare against the same draft command.
Its diagnostics differ from the full check. Read the summary on stderr.
For `check-hand`, exit 1 includes existing diagnostics. Exit 2 indicates
a setup or parsing problem. Exit 3 means no diagnostics but incomplete
evidence. Treat any unexpected exit or missing summary as a failed run.
If a file was skipped or the checker stopped, fix that first.

Resolve argument and return mismatches. Investigate every untracked value,
even with a clean diff. Dynamic calls, untyped receivers and declarations
with no body can hide errors. Keep an uncertain draft outside `sig/` until
you can support it. Repeat the draft check after edits. Avoid
`check --frozen` here because a changed declaration can trigger inference.

Compare each claim with the reason inference stopped, including claims
that produced no diagnostic.

```sh
bundle exec ruby "$tools/typing-list" --review "$work/list.json" > "$work/claims.json"
```

Read `prior_reason` alongside the source evidence you recorded. If it is
null, inspect the old declarations under `$work/before`. A change can
replace an already typed position. Check every overload, interface and
caller affected by that replacement. A missing reason does not clear
a claim.

## Comparison

Keep the first generated tree unchanged. Compare against that same snapshot
and save each batch separately. Use the same checker, source files and scope.

```sh
time bundle exec ruby "$tools/typing-loss" --draft "$work/before" > "$work/overlay.json"
diff -u "$work/before.draft" "$work/after.draft"
```

Require `draft: true`, a matching baseline and the same denominator. Exit 1
from the comparison means a type was lost. Inspect `newly_untyped` and the
diagnostics by location and message. Separate incomplete evidence from errors.
Never infer a clean comparison from equal totals.

Keep a generated type wherever it exists. If a handwritten member replaces
an entire method, preserve its existing parameters, returns and overloads.
Check the defining signatures of every referenced interface and alias.
If a conflict remains, set aside the smallest conflicting declaration and
check the rest together again. Recheck any claim that relied on it.
Review callers outside the checked folders, including test sources, and look
for inputs that may be nil. Observations from tests cannot establish a type.

Report the baseline and the change in `after` separately. Count each place
once, including any overwritten position only in the baseline. List replacements,
direct losses and new diagnostics. Do not run ordinary stats or check on a
changed signature tree. They can start another generation. Keep the trial
overlay private and provisional until full verification in a separate copy.

## Leaks

The combined report can rewrite generated signatures even with zero leaks.
If any baseline slot is untouched, return to the inventory. Otherwise
freeze the checked draft for review.
Stop other writers. Copy only a self-contained disposable app with no links
or configuration pointing back to writable files in the original. Otherwise
use a fresh isolated environment with the same paths. Keep the same offline
dependencies. If isolation is unavailable, report leaks pending.

```sh
review=$(mktemp -d "$work/review.XXXXXXXX") || exit 1
cp -RP . "$review/app" || exit 1
(
  cd "$review/app" &&
  { time bundle exec sigfactory assumed --roots --json --with-inputs > "$review/review.json"; }
) 2> "$review/timing.log" &
analysis=$!
```

While it runs, trace unresolved callers and prepare repairs outside the
app. Keep both copies unchanged. Collect the result in the same shell.

```sh
wait "$analysis" &&
diff -r "$work/before/sigfactory" sig/sigfactory &&
diff -r sig/hand "$review/app/sig/hand" &&
cp "$review/review.json" "$work/review.json"
```

If any step fails, stop and mark the report unavailable. Never reuse an old
report. Apply findings only to the frozen revision. Later edits need their
own review. Stop the background job with the trial at minute 60.

This analysis runs its own inference rounds. Time them separately. Its
findings concern the handwritten claims. They do not certify the overlay.
Read the `assumed`, `leaks` and `roots` arrays there. The command already
ran both checks. On versions without `--with-inputs`, run
`bundle exec sigfactory assumed --json` and
`bundle exec sigfactory assumed --leaks --json` instead. A separate
roots run repeats both checks.

If you have `review.json`, start with the assumptions shared by several
declarations. From the combined report, make a private reading list
without running inference again.

```sh
ruby -rjson -e '
  rows = JSON.parse(File.read(ARGV.fetch(0))).fetch("roots")
  groups = rows.select { |row| row.fetch("declarations").any? }
  groups.sort_by { |row| -row.fetch("declarations").uniq.size }.each do |row|
    puts JSON.generate(row.slice("kind", "site", "premise", "declarations"))
  end
' "$work/review.json" > "$work/groups.jsonl"
```

For each group, trace the common input once, then check each declaration
against every remaining path. Record the evidence or withdraw the
unsupported part. A declaration may occur in multiple groups. Do not sum
the group sizes or treat a missing group as proof. Check raw leaks and
groups without matched declarations separately. Save repairs separately for later validation. Keep unverified edits out of the reported revision.

Even when the writer-alone count is zero, inspect leaks, including unread
rows. Record which input would break each claim and where it is checked.
Use [premise roots](premise-roots.md) to find shared assumptions. Check
circular support and later writes to collections. Only add a guard if
the application should reject the excluded values. Remove redundant
promises. Keep repairs separate until a later full run verifies them. Repeat
the same tests with the original seed and compare failing names.

## Timing

Give a range for the first useful report separately from the time left
for verification. Keep the deadline separate from the estimate. If estimates
lack evidence, say so and name the next observation, such as round three.
Read progress from `baseline.log` when available. Use comparable app sizes,
completed round times and the historical range of round counts. Revisit
the estimate if the run outlasts that range. Without round timings, use
comparable completed runs or leave the estimate unknown.

Estimate drafting from remaining places and observed places per minute.
Use the longest remaining concurrent task and add the work that must follow.
Reserve time for checking, leak analysis and the suite. Never count a
running command as complete. Save the last complete outputs separately
from work in progress.

## Run record

Append one row per trial to the private record. At each checkpoint save the
last verified revision and any pending measurements separately. Use one
wall clock. Split time into reading, writing, checking and waiting.
Record idle time waiting for leak analysis separately from its elapsed time.
Record setup time separately and stop work at minute 60.

| Revision and change | Model | Reasoning effort | 10 min | 20 min | 40 min | 60 min | Active / waiting | Full runs / leak runs | Drafted / skipped / untouched | Known wrong / lost | Leaking claims / written | Longest delays | Setup | Startup / inference / drafting / checks (s) | First estimate / actual | Largest timing error | Longest silence |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |

Report `types.total - types.untyped` over the fixed `types.total` at baseline
and give the overlay estimate separately, with separate class, interface and void counts. The
`type_coverage` field measures method results alone. Separate handwritten
from derived types. Include gains, losses, active and waiting time, full
runs, known wrong types, unchecked places and remaining assumptions.
List existing test failures separately. A matching failure set still
leaves the suite red. Exclude unsupported declarations and broad fillers
from the result. Never present an unverified draft as a confirmed gain.

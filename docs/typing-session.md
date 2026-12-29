# Rails typing command reference

Start with the [Rails typing skill](../.agents/skills/sigfactory-type-app/SKILL.md).
Use these commands as needed in the same shell.

Work from the app root. Use a sigfactory checkout matching the bundle.
The tools in `bin/` below live in that checkout. Keep the report directory
private and outside the app. Reports contain application code.

## 1. Establish the baseline once

If you need to rebuild a native extension, first review its build code
and cache the exact locked gem outside the app. In a disposable offline
environment with an isolated gem directory, use `gem pristine NAME -v VERSION`
for one reviewed gem at a time. Omit `--only-missing-extensions`. RubyGems
4.0.20 and 4.1.4 select all gems with missing extensions when that flag
is present, even if you supply a name and version. Check the restored
names against the ones you reviewed.

Start with a disposable offline copy that already [runs sigfactory](../README.md#quick-start).
Each copy is a new folder, so run `bundle exec sigfactory allow` once in
it, after the person who owns the app has agreed to run it there.
Pin the app revision, Ruby, dependencies, checker and test seed. Prefetch
dependencies and keep gems and caches outside the project. Never copy a
dependency's source into the app. Use the test environment with no secrets.
Run the suite and record failures by name. Record active time separately
from time waiting for commands. Use a single clock for overlapping work.
For example, if you spend six minutes reading callers during a ten-minute
run, record six minutes of work and four minutes of waiting. Keep the
command's ten-minute duration separately. Work from an unchanged copy
while commands run. Keep proposed edits outside the running project.

Before the first run, count Ruby files in the offline cache.

```sh
ruby -e 'puts Dir.glob("vendor/cache/**/*.rb", File::FNM_DOTMATCH).count { File.file?(_1) }'
```

A nonzero count calls for a closer look. `bundle cache --all` can leave a
second checkout of a Git dependency under `vendor/cache` even when
`BUNDLE_PATH` points outside the app. Sigfactory may read that copy as
application code, adding work to every round and changing the inferred types.
A cached `.gem` archive alone adds no Ruby files to this count.

If your setup added those copies, start from a clean copy of the same
revision. Keep both the install directory (`BUNDLE_PATH`) and the offline
cache (`BUNDLE_CACHE_PATH`) outside the app. Run `bundle install --local`
with the same lockfile and check the count again. Preserve any source the
app ships or loads from that directory.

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

Save notes in `$work` while generation runs.

To focus source review during the final checks, you can start that same
generation with [`rbs --preview`](commands/README.md#drafting-during-final-checks).
When the log announces a provisional directory, use that exact path as
`$preview` in another shell with the same environment.

```sh
bundle exec ruby "$tools/typing-list" --preview "$preview" > "$work/candidates.json"
```

Read the candidate bodies, callers and readers in the private workspace.
The list can miss open positions and include ones the final run will type.
Keep the running project unchanged. Never use provisional signatures as
evidence or load them in a checker. Discard the candidates if generation
fails. After success, build the regular inventory below before writing RBS.

Collect the exit status in the original shell. If it fails, inspect
`baseline.log` and stop before copying any signatures.

```sh
wait "$generation"
```

After a successful exit, keep the app unchanged through these commands.

```sh
cp -R sig "$work/before"
time bundle exec sigfactory check --no-baseline --json > "$work/before.check"
time bundle exec sigfactory stats --json > "$work/before.stats"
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
that was already typed. Track the remaining gap after each full run.
Report how far you fell short if the evidence runs out.

## Inventory

To read one small batch at a time, use the same private baseline throughout.

```sh
touch "$work/notes.jsonl"
ruby "$tools/typing-list" --next "$work/list.json" "$work/notes.jsonl"
```

Read the returned bodies, candidate callers and reasons. The batch stays
within one file and stops at eight slots unless a single method needs more.
For each slot you examined, record its returned ID and either a draft with
evidence or a specific obstacle. For example, replacing the example IDs:

```jsonl
{"id":"example-1","draft":"Integer","why":"Both return branches yield integer literals."}
{"id":"example-2","skip":"caller","why":"An indirect caller passes an argument from an unchecked source."}
```

Keep one line per ID in `notes.jsonl`. Choose a skip reason from
`skip_choices`. After checking a batch, update rejected drafts and run
the command again. An empty batch with zero untouched slots ends the pass.
These counts track your notes. They cannot establish coverage or correctness.

Use `files` in `list.json` to group work by folder. Track each row's
`subject` and each `missing` entry's `slot`. Keep the baseline list intact.
Mark a slot drafted with its evidence, or blocked with a concrete reason.
Check for untouched slots at each checkpoint. Report any unfinished ones.

Its `counts.untyped` must match `types.untyped` in
`before.stats`. Start with files containing methods used in many places.
If you already have output from `bundle exec sigfactory untyped --lines --json`
for the baseline, pass that file to `typing-list`. The estimated number of
affected calls is an upper bound. Avoid rerunning `untyped --lines` for
each batch. A changed lockfile can trigger another full computation.

For each method, read the body, the reason inference stopped and the
possible callers. Confirm each receiver. Search separately for indirect
uses, aliases and calls through blocks. Check defaults, early returns,
rescues, unsaved records and every write to an instance variable.
A test can disprove a signature. Values observed in tests cannot justify it.

Check `possible_replacements` in the preview or inventory. In Shop, a
test can define `def @item.price = nil` on a single item. Follow that
object to the call and check whether the replacement is still active.
A `receive_without_response` entry flags a call such as
`expect(cart).to receive(:items)` with no explicit response. Check for
an earlier stub. If the call can return nil, follow that value to the
next argument as well as checking the result type.

These sites match by name across the checked Ruby files, including the
tests added by `check_tests`. Search separately for stubs and dynamic
definitions even when the field is absent.

Keep a note beside each proposed type with the reason it was missing and
the evidence that answers that reason. For example, if the recorded reason
names an untyped argument, follow it to its producer. If another definition
can replace a method, inspect both definitions. Resolve a shared source
once before writing promises for each caller. A successful draft check
does not clear the original reason.

When a call returns `untyped` despite known inputs, check the receiver, arguments
and block result. A missing overload or an `untyped` return declaration can look
like a checker limitation. Reproduce with the same declarations in both checkers,
then compare generated signatures by position. A typed expression can still leave
the method unsigned when a separate safety check rejects it.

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
time bundle exec ruby "$tools/check-hand" --since-sig "$work/before" > "$work/after.draft"
```

Use the saved copy of all of `sig/` from before the edits. Both checks
read the same Ruby files. The tool substitutes the draft in a temporary
tree and prints only new diagnostics. Evidence and review notes can
include existing issues. Check each `Draft loses` entry against the old
declaration. A suggested declaration restored that slot in the saved
signatures. It still needs review against the implementation.

Read the summary on stderr. Exit 1 means new diagnostics. Exit 2 indicates
a setup or parsing problem, including edits inside the generated tree.
Exit 3 can mean direct type loss, incomplete evidence or a review note.
Treat any unexpected exit or missing summary as a failed run.
If a file was skipped or the checker stopped, fix that first.

If a method declared to return `bool` ends in an untyped safe call
like `items&.empty?`, check whether the receiver can be nil. A nil
receiver returns nil. This review covers a direct final expression or
final `return`. Check branches and intermediate variables yourself.

An exit of 3 can also mean that an array element needs review.
The tool checks reads by index (`[]`, `at`, `slice`, `slice!`, `delete_at`)
and operations that can return nil on an empty array (`first`, `last`,
`sample`, `min`, `max`, `shift`). When a draft method returns the result
or a caller passes it as an argument, the tool can repeat the check with
implicit nil enabled. It reports a new mismatch at that value separately.
Check the index against the array length or confirm the array cannot be
empty on that path. If nil is possible, handle it or allow it in the type.
The review follows chains such as `preferred.first || available.first`.
Check that at least one list has an element or provide a final default.
A direct read after `return default if rows.empty?` can use the nonempty
list. This protects positions `0` and `-1` only, with no intervening statements.
The review also follows a local variable assigned in an `if` or `unless`
branch that can reach the return.

A hash lookup can also return nil for a missing key. The draft check
flags some reads with literal keys on literal hashes and filtered
collections. Verify that the key is present or handle the missing case.
For a literal hash, this includes a direct alias that removes a key
with `clear`, `delete`, `shift` or `replace` before the read.
The check cannot trace every lookup through branches and local variables.

Where the checker can add a separate test target, it also looks for
array and hash arguments in extra test sources. It reads these files without
running them. Their calls can raise review questions but cannot support
a promise or change the app's diagnostic count. Inspect excluded callers
manually, including any tests the checker could not add.

With `check_tests` enabled, look for `Review` lines about RSpec stubs.
For example, suppose a spec contains these two lines.

```ruby
allow(ParcelSource).to receive(:label).and_return(nil)
ParcelProbe.render(value: ParcelSource.label)
```

Check both the result of `ParcelSource.label` and the `value:` parameter
of `ParcelProbe.render`. If both drafts require `String`, the same stub
can raise two questions. Allowing nil in one declaration only resolves
that question. Review each declaration against its own contract.

The draft check follows a literal replacement to an immediate call in
the same example when the checker identifies the methods. It can also
follow the result through a local variable into the next call. For a
stub constrained by `with(key: "box")`, the call must use the same
literal arguments. Keyword order can differ. Inspect
hooks, computed replacements and intervening calls separately. A stub
can expose a conflict with a draft but cannot establish the app's type.

A setup block or a single instance method named `setup` that starts
with an unconditional `skip` excludes tests in that class body.

In an Active Support test, the draft check also recognizes a Mocha
replacement such as `ParcelSource.stubs(:label).returns(nil)` followed
by `ParcelSource.label`. Start the test with the stub and read the
result in the next statement. The test can also assign a literal to a
local immediately before the stub and pass that local to `returns`.
For `ParcelSource.stubs(:tag).with("box").returns(nil)`, the check
follows `ParcelSource.tag("box")` when it resolves both methods.
It skips a different key, computed arguments and block matchers.
The same checks apply to `expects(:tag).returns(nil)` and
`expects(:tag).once.with("box").returns(nil)`.
If the next statement is `ParcelProbe.render(value: ParcelSource.label)`,
check the draft for `value:` as well as the one for `label`. A conversion
such as `ParcelSource.label.to_s` breaks that direct flow.

For a local object, the test can assign it first and then stub a method.
A call on that object may read the replacement inside the app. For
example, `assert_raises(ArgumentError) { item.deliver }` can exercise
a stub of `item.label` when `deliver` starts with `code = label`.
Both `assert_raise` and `assert_raises` work with no arguments or with
exception classes named by constants.
The draft check follows one such call when the checker identifies a
single definition with no parameters. A read in the opening condition
of an `if` or `unless` happens before Ruby chooses a branch. Check reads
inside either branch by hand.

In an RSpec helper example, suppose `buyer` and `viewer` are typed
`let` values and the checker identifies `buyer` as a `Customer`.

```ruby
allow_any_instance_of(Customer).to receive(:badge).and_return(nil)
expect(helper.caption(buyer, viewer)).to eq("no")
```

If `caption(customer, viewer)` starts with `if customer.badge(viewer)`,
the draft check flags a `String` result for `Customer#badge`. A `String?`
result allows the replacement. Check the helper yourself if it can
return before calling `badge`.

For a handwritten instance variable, check test calls to
`instance_variable_set` that use the same literal symbol or string.
The draft check lists possible matches in the test sources it reads.
Confirm the receiver and follow the assigned value to its readers.
A name match alone proves nothing. Check dynamic names separately.

Resolve argument and return mismatches. Investigate every untracked value,
even with a clean diff. Dynamic calls, untyped receivers and declarations
with no body can hide errors. Keep an uncertain draft outside `sig/` until
you can support it. Repeat the draft check after edits. Avoid
`check --frozen` here because a changed declaration can trigger inference.

Compare each claim with the reason inference stopped, including claims
that produced no diagnostic.

```sh
bundle exec ruby "$tools/typing-list" --review "$work/list.json" "$work/before" > "$work/claims.json"
```

Read `prior_reason` alongside your evidence. Compare each claim with
every declaration in `previous`, even when the reason is null. A change
can replace an already typed position. Check every overload, interface
and caller affected by that replacement. If `previous` is empty, look
in `$work/before` for declarations the tool could not match. A missing
reason or declaration does not clear a claim.

If the [comparison tool](typing-list.md) in your checkout supports
`--draft`, check for directly displaced types before paying for another
full run.

```sh
time bundle exec ruby "$tools/typing-loss" --draft "$work/before"
```

Check for `"draft": true` in the output. Exit 1 means a place lost its
type. Repair direct losses now. Without this option, skip this step.
An ordinary comparison before regeneration can miss a lost result
because its old generated declaration is still present. Always repeat
the comparison after regeneration to find indirect losses.

## Comparison

Count actual inference runs, including those triggered by other commands.
Leak analysis can run another series of rounds even when it leaves the
generated files unchanged. Time it separately. Before starting another
batch, check that you can still run generation, checks, leak analysis
and the suite on the exact version you intend to report.

```sh
time bundle exec sigfactory rbs
time bundle exec ruby "$tools/typing-loss" "$work/before" > "$work/loss.json"
time bundle exec sigfactory check --no-baseline --json > "$work/after.check"
```

Read `loss.json` even if the comparison exits with status 1. For an
intermediate batch that needs more edits, its `after` object already
gives the whole-app type counts. Use it for planning only. First verify
that `before` matches `types` in `before.stats` and the denominator is
unchanged. Investigate any discrepancy before continuing.

Run full statistics on the final version and whenever you need call or
verified coverage. Compare `types` with `after` from the same run.

```sh
time bundle exec sigfactory stats --json > "$work/after.stats"
```

### Separate the sources of coverage

Keep a copy of the complete `sig/` from an independent run without
handwritten declarations in `$work/generated-only`. Use the same Ruby
sources, configuration, tool versions and dependencies in both runs.
After regenerating with the handwritten signatures, run

```sh
bundle exec ruby "$tools/typing-origins" "$work/generated-only" > "$work/origins.json"
```

The report counts positions in application and test Ruby files separately.
A null test section means there were no separate checked test files.
Seven counts add up to each total, including results declared `void`.

The inventory counts instance variables written in method definitions.
Inspect `possible_test_block_write_lines` separately. It counts distinct
lines per file flagged by `BlockSelf.test_writes` in setup, teardown and
test blocks. Check the receiver and deduplicate by class and variable
against the inventory before extending the total. Multiple assignments
can share a line or write the same variable. Other DSLs and ambiguous
lines can escape this scan.

`defs_on_other_receivers` counts each explicit `def` on a receiver other
than `self`, including nested definitions. For example, two tests can
both define `def cart.price` with different results. Review these sites
individually. The parameter count is a syntax count of direct parameter
nodes, including anonymous rest arguments and block parameters. Neither
count measures coverage or adds to the total.

- `handwritten` and `generated_*` count positions supplied by one side
  alone. Of the handwritten positions, `handwritten_previously_typed`
  counts those already typed in the independent run. This includes
  parameters copied to keep a method's shape.
- `both` means either side by itself supplies a type. `combined_only`
  requires the two sets of declarations together. `untyped` remains open.
- `generated_also_typed_before` means the same position had a type in
  the independent run. Its type may have changed. Inspect the declarations
  before attributing the current type to code alone.
- `generated_newly_typed` counts previously untyped positions. Keep them
  separate as potentially dependent on promises. `generated_new_place`
  counts generated positions absent from the independent run, for example
  a delegated parameter that appeared only after regeneration.

Check `added_places`, `removed_places` and `lost_types` even when the
total stays the same. The last counts positions still present that lost
their type. This comparison does not check dispatch or close leaks.

### Compare diagnostics

Compare diagnostics on every run, including intermediate batches.

```sh
LC_ALL=C sort "$work/before.check" > "$work/old"
LC_ALL=C sort "$work/after.check" > "$work/new"
LC_ALL=C comm -13 "$work/old" "$work/new" > "$work/added.check"
```

Compare the full diagnostics with `before.check` by location, kind and
message. A draft can change the types of other methods only after
regeneration. Follow new errors back through changed results and their
callers, even when the draft comparison was clean. A stable number of
diagnostics can hide one new error and one resolved error.

Exit 1 from `typing-loss` means at least one newly untyped place.
If a place lost its type, inspect the reported hand line. Restore just the
missing part of its earlier declaration. The tool tries replacements in
memory. An unresolved loss needs a smaller comparison in a fresh copy.
The earlier declaration may name an interface such as `_Needs_is_a_p`, which
regeneration deletes once no generated signature uses it. Declare an
interface of your own with the methods it listed, and name that one.
Group edits by shared state, forwarded calls and method names. Inspect
the generated signature diff across all files, including other classes
with the same method name. Split the suspected group and regenerate in
separate copies from the same baseline to confirm the cause. Keep
independent changes. Never accept a loss simply because the total improved.

## Leaks

```sh
time bundle exec sigfactory assumed --roots --json --with-inputs > "$work/review.json"
```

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
groups without matched declarations separately. Batch the repairs before
the next full run. Keep unverified edits out of the reported revision.

Even when the writer-alone count is zero, inspect leaks, including unread
rows. Record which input would break each claim and where it is checked.
Use [premise roots](premise-roots.md) to find shared assumptions. Check
circular support and later writes to collections. Only add a guard if
the application should reject the excluded values. Remove redundant
promises. A changed revision requires fresh generation, comparisons and leak
checks. Run the same tests with the original seed and compare failing names.

One matching argument or return type does not make a declaration redundant.
Before trying a removal, save the current signatures, including handwritten
files and `sigfactory/`, outside the app. The original baseline can miss
types gained since then. In a disposable copy with time for a full comparison,
use a fresh directory for each trial.

```sh
trial=$(mktemp -d "$work/removal.XXXXXXXX")
cp -R sig "$trial/before"
# Remove the candidate declaration in the disposable copy.
time bundle exec sigfactory rbs
time bundle exec ruby "$tools/typing-loss" "$trial/before" > "$trial/loss.json"
```

Exit 1 means a position lost its type. Review the JSON even if diagnostics
stayed unchanged. Keep the
declaration if removing it loses another type. Repeat the [comparison](#comparison)
against the original baseline for the revision you intend to report.

## Sample the promises

Pick the promised positions from `claims.json`, those with a `prior_reason`, with a fixed seed.

```sh
ruby -rjson -e '
  rows = JSON.parse(File.read(ARGV.fetch(0))).fetch("claims").select { _1["prior_reason"] }
  warn "#{rows.size} promised positions"
  rows.sample(30, random: Random.new(1)).each { puts JSON.generate(_1.slice("path", "line", "subject", "type")) }
' "$work/claims.json" > "$work/sample.jsonl"
```

Give a fresh agent the sample and the application, without your notes. Ask it to
find, for each row, a value that can arrive there and that the type excludes,
reading the original source. Fewer than 30 promises means it reads all of them.
A value that only a test passes counts as wrong too, since a test is a caller of
the code. That includes a bad input a test passes to see it raise. Report how many
wrong rows the application reaches and how many only tests reach, and count them
the same way in every run.
If you cannot start another agent, report the sample as unread. Reading your own
claims is a self-review.
Report the rows read and the rows found wrong, then correct or remove the wrong
ones and regenerate. Say whether that happened. A sample with no wrong type does
not show that the rest are right.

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
wall clock. Record setup time separately and stop work at minute 60.

| Revision and change | 10 min | 20 min | 40 min | 60 min | Active / waiting | Full runs / leak runs | Drafted / blocked / untouched | Known wrong / lost | Leaking claims / written | Longest delays | Setup | Startup / inference / drafting / checks (s) | First estimate / actual | Largest timing error | Longest silence |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |

Report `types.total - types.untyped` of the baseline over the fixed `types.total`
as derived, and the promised positions beside it, with separate class, interface
and void counts. A position typed after regeneration that is neither is derived
with the help of a promise. Report it on its own. The
`type_coverage` field measures method results alone. Separate handwritten
from derived types. Include gains, losses, active and waiting time, full
runs, known wrong types, unchecked places and remaining assumptions.
List existing test failures separately. A matching failure set still
leaves the suite red. Exclude unsupported declarations and broad fillers
from the result. Never present an unverified draft as a confirmed gain.

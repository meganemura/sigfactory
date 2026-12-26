---
name: sigfactory-lean-verification
description: Recover and verify Ruby and Rails types in sigfactory. Use when choosing a type recovery experiment, modeling a contract in Lean 4, checking Ruby or Rails counterexamples, or validating generated RBS and measuring coverage in Steep.
---

# Verify type recovery in sigfactory

Work from the sigfactory root. Read [the repository instructions](../../../AGENTS.md), [the research goals](../../../docs/goals.md), and [the current decision](../../../verification/PLAN.md). Check the working tree and preserve existing changes. The targets are Writebook and Campfire at their pinned commits (see [the targets](../../../docs/goals.md#target-applications)); choose each contract from what Writebook calls, check it on Campfire, and report progress on both. The shop fixture is the regression fixture: run the smoke run below after a change, and keep its conformances passing. Boot a target only in a copy of its pinned commit, in the test environment, as [the plan](../../../verification/PLAN.md#writebook) says. Read any other application as static input only, and run executable reproducers for it in the shop or a synthetic application.

## Reproduce an existing result on the shop

Run the commands from the repository root. Use Ruby 3.4, the Bundler versions from the two lockfiles, and Lean 4.36.0 on `PATH`. Install the verifier and fixture bundles separately. For a separate checkout, give the receiving agent the matching `verification/` sources, including any uncommitted experiments it needs to reproduce. Keep run output under `tmp/`.

~~~sh
BUNDLE_FROZEN=true bundle install
(cd test/fixture/shop && BUNDLE_FROZEN=true bundle install)
lean --version

mkdir -p tmp
run=$(mktemp -d "$PWD/tmp/lean-verification.XXXXXX")
bundle exec ruby verification/dependencies/cache_shop.rb "$run/cache"
bash verification/pipeline/lean_smoke.sh "$run/cache" "$run/smoke"
~~~

Use an existing verified shop cache in the last command to reuse downloads. The cache fetcher uses the fixture lockfile and SHA-256 checksums. Choose a cache for the Ruby platform in use and keep the lockfiles intact if setup fails. A native archive or installation may require a compatible Ruby build, headers, and compiler.

The smoke run inventories the shop lockfile, loads selected Rack and Rake entry points from verified packages, and requires at least one emitted dependency method. The isolated pipeline compiles the Lean certificates and checks valid and invalid Steep callers. The portable pipeline then checks the shop with the generated dependency RBS. Start with `dependencies/coverage.json`, `dependencies/sig/evidence.json`, `dependencies.log`, and `portable/portable.json` inside the output directory. The shop's regular collection-backed tests are a separate suite.

When adapting the smoke plan, keep a method that returns one of its arguments unchanged. The current isolated runner expects an argument-projection certificate, and the Rake entry supplies that example.

The smoke run writes an argument-projection certificate for the Rake example. Check it independently against the Lean model using the `run` directory from the commands above.

~~~sh
(
  set -eu
  proof=$(mktemp -d "$run/proof.XXXXXX")
  lean -o "$proof/Projection.olean" verification/lean/Projection.lean
  LEAN_PATH="$proof" lean "$run/smoke/dependencies/Certificates.lean"
)
~~~

To check that the extractor rejects stale evidence, add a newline to a copy of the captured runtime file. The certificate generator should exit with `Stale runtime`.

~~~sh
(
  set -eu
  deps="$run/smoke/dependencies"
  stale=$(mktemp -d "$run/stale.XXXXXX")
  mkdir "$stale/sig"
  cp "$deps/runtime.json" "$stale/runtime.json"
  cp "$deps/sig/evidence.json" "$deps/sig/readers.rbs" "$stale/sig/"
  printf '\n' >> "$stale/runtime.json"
  if bundle exec ruby verification/returns/projection_certificates.rb "$stale" > "$stale/conformance.log" 2>&1; then
    exit 1
  fi
  grep -Fx 'Stale runtime' "$stale/conformance.log"
)
~~~

## Set up a target application

Each target is a submodule under `verification/targets/`, at its pinned commit. Leave the submodule unchanged, and make changes for a run, such as the Ruby version, in a copy outside this repository. Take the targets in the order of the research goals: CodeTriage first.

CodeTriage and Lobsters have checksums in their locks, and `bash verification/targets/run.sh <codetriage|lobsters> <new output directory>` prepares the target and runs `verification/pipeline/run.sh` on it. [The targets notes](../../../verification/targets/README.md) give what it needs, such as `SIGFACTORY_POSTGRES_URL` for CodeTriage's datetime columns, the folders it keeps, and how long it takes.

For Writebook:

~~~sh
git submodule update --init verification/targets/writebook
cp -r verification/targets/writebook /tmp/oss/writebook-run
rm /tmp/oss/writebook-run/.git
cd /tmp/oss/writebook-run
echo 3.4.10 > .ruby-version
gem install bundler -v 2.5.18
bundle _2.5.18_ config set --local path /tmp/oss/bundle
BUNDLE_FROZEN=true bundle _2.5.18_ install
RAILS_ENV=test bin/rails db:prepare
~~~

To measure sigfactory on the copy, add `gem "sigfactory", path: "<this checkout>"` and `gem "scarp", "0.2.0"` to its development group, write an `rbs_collection.yaml` that ignores `ractor-dispatch`, and run `bin/rails db:prepare` and `bundle exec sigfactory init` there. `bundle exec scarp stats --format=csv` then counts the typed and untyped calls of each checked file.

To run the static portable check on the target, use a second copy of the submodule whose `Gemfile.lock` is the anchored lock that `dependencies/anchor_lock.rb` writes, and point the conformances at the prepared copy, both those that boot the application and those that boot the shop on its gems: `SIGFACTORY_TARGET_GEMFILE=<prepared copy>/Gemfile SIGFACTORY_CONFORMANCE_GEMFILE=<prepared copy>/Gemfile bash verification/pipeline/run.sh <anchored copy> <cache> <new output directory>`. On Writebook it takes about 2.5 minutes with scarp.

For Campfire, use `verification/targets/campfire` and Bundler 4.0.13.
Neither lock has checksums. Anchor it before the inventory, as [the archive notes](../../../verification/dependencies/README.md#anchoring-a-lock-without-checksums) show. For an RBS collection, ignore `ractor-dispatch` in `rbs_collection.yaml`.

Record each result as one record per unit, one item per line, so the counts in [the goals](../../../docs/goals.md#target-applications) can be made from it.

## Run one iteration

1. **Choose a concrete gap.** Start from a missing call, an unexpected diagnostic, or an unresolved entry in `coverage.json`. Find the nearest generator, conformance, and certificate in [the verification notes](../../../verification/README.md). Record the baseline, including the checked file set and tool versions.
2. **State a falsifiable contract.** Name the owner, receiver and argument domain, result on normal completion, failure cases, and relevant version or platform. For a dependency, locate the implementation in the checksum-verified archive. Compare it with the live method's owner, source location, arity, and dispatch where observable. For an application rule, use the parsed body, schema, and already supported signatures.
3. **Specify, and check conformance independently.** Model the rule in a small `.lean` file. Where the evidence supports an executable check, prove what its acceptance implies for the declarative property. Name the assumptions about Ruby, and add no `sorry`, `admit`, or custom axioms. Conformance ordinary calls and a counterexample in Ruby or Rails.
4. **Validate evidence against the actual inputs.** Check the active method and its source, then reparse the generated RBS and compare actual types with the recorded facts. Exercise a bad declaration and, where the rule depends on coverage or freshness, a missing or stale fact. Preserve the reason for unsupported cases.
5. **Exercise the checker and measure the complete run.** Run the focused conformance and affected pipeline. Test valid and invalid callers with scarp, the checker the scripts use where it is installed. Run Steep (`SIGFACTORY_CHECKER=steep`) only to confirm that the two agree, as a scheduled run does. Add pinned RBS::Test observations when the claim spans that tool. Compare distinct diagnostics by path, line, column, severity, code, and message on the same files with the same inputs. Explain changes and keep raw counts where available.
6. **Record the result.** Update [the plan](../../../verification/PLAN.md) with the remaining assumptions, next priority, and its exit test. Put substantial findings and conformance commands in [the experiment notes](../../../verification/README.md). Record any check that could not run and what blocked it.

Keep declarations grounded in evidence. Record unknowns and excluded cases with a reason. Keep Lean and conformance tooling under `verification/` unless the task calls for a product change. Use the conventions in [AGENTS.md](../../../AGENTS.md) for changes that reach `lib/`.

## Say what a Lean proof holds for

[Choosing a proof for a contract](proofs.md) covers sources, repeated writes, and how to check whether a premise can go.

The machine of a gem user has no Lean. A proof helps that user only when it holds for every application: sigfactory then ships what the proof allows, and not the proof.

- **Write the theorem for every application first.** State it over what the contract reads: the facts, each table of `RUN_TIME_VALUES` as an argument, and the premises as hypotheses. It names no value of the shop or of a target. `success_has_scalar` in `verification/contracts/gems/actionpack/strong_parameters/StrongParameters.lean` is such a theorem: it holds for every input.
- **Prove a checker, and let Ruby make the plan.** Some rules decide per application: which keys, which columns, which methods. For such a rule, Lean defines a function from the facts and a proposed plan to accept or refuse, and proves that an accepted plan has the property. Ruby makes the plan. Ruby is checked, never trusted. When a contract moves into the gem, tests hold its Ruby check to the Lean function on the same cases, because the gem cannot call Lean.
- **A certificate is a test.** A generated Lean file for the shop or a target says that the pipeline wrote, for that application, what the theorem allows. It runs where sigfactory is built. No type that a user gets stands on a certificate of another application.
- **Show that a certificate can fail.** For a new or changed certificate, run it with its subject taken away: once with the type removed from both the report and the RBS, and once with the type changed in one of the two. Each run must fail. A certificate that passes with nothing to check says nothing. Keep the two cases as a test.
- **Copy the parameter contract.** It is the folder `verification/contracts/gems/actionpack/strong_parameters/`: `accepts` in `StrongParameters.lean` is a checker with its two theorems, `certify` in `strong_parameters.rb` decodes the two sides and hands them to Lean without comparing them itself, and `strong_parameters_certificate_test.rb` holds the cases that must fail. The two sides come from two places: the table from the read of the locked source, the alias from the written RBS.
- **Give a new contract a folder of its own.** `verification/contracts/README.md` has the layout: `gems/<gem name>/<contract>/` or `shapes/<rule>/`, with the contract class, its Lean model, its conformance, and its tests. The README also has the one form of a contract: a class that inherits from `Contracts::Contract`, with a head (`about`, `after`, `stands_on`, `at_run_time`, `observed_by`, `assumes`) and three methods (`write`, `examples`, `certify`). The pipeline finds the folder, so a new contract changes no shared script.
- **Give a writer a table before you write another.** Each contract came with a certificate writer of its own, and `ls verification/*/*certificate*.rb` listed 44 on 2026-12-14. Before you add one, find a writer whose evidence has the same shape and give it the new contract as a row. That count goes down, not up.
- **Check that each hypothesis of a theorem can hold.** A premise quantified over every expression, such as "whenever any `given` node's inner expression returns a value, it has the node's type", is false for every program, and the theorem resting on it says nothing while it still compiles with the standard axioms. Quantify a premise over the program's own parts only (`e ∈ p.writesReachable reach c x`), and when the computable checker cannot decide that membership, restrict the function inside the proof with a classical `if e ∈ W` instead. Before you accept a premise, name one run that satisfies it.
- **Give the checker every node its refusal reads.** A rule that refuses on a shape (an alias, a havoc, a hypothesis outside Γ) proves nothing about a program whose plan leaves that shape out: the refusal check passes on the plan, not on the code. When a rule starts to read a new node kind, check that the Ruby plan builder emits it, and keep a real-checker test where adding that one statement to the source turns a typed row into a refusal. The method result gate shipped first with the translator recording literal aliases and the plan never writing them. A translation made for one rule can also lose what another reads: the Prism translator keeps writes, not values (return, next, and/or, case become their last part), so the result rule takes only bodies on an allowlist of value-exact nodes. Measure the new rule on a real app and read a few types it keeps against the source before you hand it on.
- **Keep Lean out of the product tests.** The test job of CI installs no Lean. A test under `test/` that runs a Lean checker refuses there, as `checker failed`. Hand the product code a stand-in checker script that answers in the same JSON, and run the real checker on the same case in a test under `verification/`, which runs where Lean is installed.

## Traps when writing a contract's Lean model

- **A contract that only observes is never certified by the pipeline.** A `write` that calls `page.observed` and adds nothing leaves the run unwritten, so `certificate` skips it and its `certify` runs only in its certificate test. Read a type the gem ships from `gives` there, not from `signatures`, which hold only what `write` added.
- **Strings bring a classical axiom.** `String` equality and `String.toList` depend on `Classical.choice`. State the theorem for every application over a type variable (`{N : Type} [DecidableEq N]`) or `List Char`, and let only the checker of one run read Strings. `#print axioms` each theorem.
- **Some String functions stop `decide`.** With `String.toLower`, `toUpper`, or `splitOn` in the computed side, a refused certificate prints that evaluation got stuck instead of "is false", and the test that holds a refusal fails. Map `Char.toLower` over `toList` and write the recursion over the list.
- **`given`, `show`, `scoped`, `instance`, and `prefix` are keywords** in the Lean the repository pins: name a variable or a def otherwise.
- **Take the last arrow of a method type** when reading its return in Ruby (`type[/.*-> (.+)\z/, 1]`): a block type has an arrow of its own before it.
- **A hypothesis the proof cannot drop is a hole in the shipped type.** When a theorem needs one about the app's objects (as `to_i` gives an Integer for every status), prove that it cannot be dropped, run the counterexample in a booted copy, and narrow the type with an overload whose shapes discharge it (`firstOverload` in ControllerResults.lean). Keep the counterexample as a case in `test/probes/`. Do not wait for a decision to ship it as an assumption.
- **Change `gives` in a test without a mock library.** The bundle has no `minitest/mock`. Define the singleton method on the contract in the test and remove it in an `ensure`, so the inherited one answers again.
- **`class_methods do` is not a nesting Bodies keeps.** A def inside Active Support's `class_methods` is keyed as `Owner#name`, the enclosing module, not `Owner::ClassMethods#name`. A marker with the ClassMethods owner finds no line, and the premise stays a bare marker.
- **A conformance on the archives boots no application of the form**, so `database: :memory` is refused. Open a database in memory of the conformance's own. The shop does not load the Active Storage railtie, so an attachments conformance cannot boot the shop.
- **Active Storage's default variant processor is mini_magick.** A lock that still holds mini_magick 4, as Writebook's does, raises at boot. A conformance that does not transform images sets `config.active_storage.variant_processor = :disabled`.
- **A shop lock checked out with CRLF has no checksum Bundler reads.** `cache_shop.rb` then stops on the first gem. Pass a copy of the lock with the CR stripped; do not rewrite the committed lock.
- **A Writebook lock checked out with CRLF has a `BUNDLED WITH` line `anchor_lock.rb` does not see.** The script looks for `\nBUNDLED WITH\n` and stops with `No BUNDLED WITH section`. Run the target pipeline on an LF copy of the lock; do not rewrite the submodule lock.
- **Writebook's Rails 8.2 `has_one_attached` and `has_many_attached` take `analyze:` and `**options`.** The 8.1 `def` lines are not in that lock, so a contract that names only those lines does not apply. Write both `def` lines as a choice of paths, then read the 8.2 bodies against the claim.
- **A probe that refuses a reader as `One?` never fires when the written type is `One`.** `One` is a subtype of `One?`. Refuse the reader as `::String`, which the written type cannot hold.

## Tie a contract to the code by premises

A contract is keyed on premises about the library's code, never on a gem version. Its Lean proof is written once, for every code that meets the premises. When a locked gem changes, a machine checks the premises again, and a contract whose premise fails goes back to `untyped` and names the premise. Write no list of versions in the code. [The plan](../../../verification/PLAN.md#current-decision) has the decision, and [the notes](../../../verification/README.md#what-a-contract-stands-on) have the checks.

When you write or change a contract:

- **Prefer a stronger premise.** Derive the fact from the locked code where you can (`DERIVED_PREMISES`). Next, hold a marker line to its method. Use a digest of a whole file only where neither works, and say why. Add no bare marker: `check.sh` fails when their count rises.
- **Write each marker with its method**, as `"Owner#name: line"` with the whole nesting as the owner. The lookup then reads that method alone. Without the owner, the first line of the file that is the text wins, and that line can be in another method.
- **Give each method a claim.** The reviewed list, `verification/metrics/premises.lock/`, holds one sentence for each method: what the contracts take from it. Write it when the method gets on the list (`method_review.rb claim KEY TEXT`). Say what the contract uses, such as "returns the block's value when the block does not raise", not what the method is for.
- **Name what the methods read at run time** with `at_run_time` in a contract class (`RUN_TIME_VALUES` in a contract of an area directory): each table in a constant and each option of the library, with how the model holds it (`argument`, `guarded: ...`, `assumed: ...`, `free: ...`). `method_review.rb reads <lock> <cache> <contract>` lists the candidates. Prefer `argument`: a model that takes the table holds for every app.
- **Name the conformances that observe the contract** with `observed_by "<name>_conformance"` in a contract class (`OBSERVED_BY = %w[<name>_conformance].freeze` in a contract of an area directory). Each conformance must call the public API so that the methods the markers sit in run: `method_review.rb observed <lock> <cache> <evidence folder>` prints the ones that no named conformance ran. A contract with this constant does not wait for a reader when a library release changes a body; one without it does.
- **A conformance writes only what it made**: a database in memory, tables of its own in a database that the run names, and the output folder. It never reads or writes the app's data, and it calls no network.
- **A signature from outside is a candidate, never a premise.** A line of an RBS collection or of a gem's own signature files says what its writer saw on some version. Do not copy one into a contract or commit one under `verification/`. Name the file in `SIGFACTORY_CANDIDATES`: the pipeline writes a candidate only when a conformance on the app's gems saw it hold, and records the others as dropped with the reason ([how](../../../verification/signatures/README.md#candidates)). A dropped candidate is never made wider to fit.
- **Prefer a rule for any type to a rule for each type.** Where the code does not look at the element (`first`, `map`, a reader of an instance variable), state the rule with a type variable in the RBS and a variable in the Lean statement, and prove it once.
- **Run each conformance with the run evidence**, `-r verification/dependencies/run_evidence.rb`, `SIGFACTORY_RUN_EVIDENCE=<folder>`, and `SIGFACTORY_REACHED=<file>`. Write the file once for a lock with `method_review.rb reached <lock> <cache>`: the methods the markers reach on that lock. Without it the check judges methods that only another lock's markers sit in, and stops on them for no reason. A `premise stopped` line means that another definition displaced a method the contracts read; the contract does not hold for that app until someone reads the other definition. A conformance stands when `definitions.judged` is `reached` and `definitions.displaced` and `closure.ran_unlisted` are empty in its evidence.

When a lock changes (a new Rails, a new target):

Run the pipeline first. A changed body of a contract with `OBSERVED_BY` does not stop it: the run prints `observed: <method> ... stands on a conformance alone` when a named conformance ran the new body, and those types stay. It stops with `nobody read the body ..., and <conformance> did not run it` when none did. The steps below are for those stops, for the contracts with no `OBSERVED_BY`, and for moving an observed method to the reviewed grade.

1. Run `ruby verification/dependencies/method_review.rb diff <Gemfile.lock> <cache> [<cache of the gems reviewed before> ...]`. It needs no run of the app. It prints each method that a marker sits in and whose body is not on the list, with the claim, the contracts, and the diff from a reviewed body.
2. For each method, read the diff against the claim, the contract, and the contract's Lean model. The question is only: does the diff touch the claim?
3. Record one decision. `accept ... --note` when the claim holds for the new body; the note says why, in one sentence. `refuse ... --note` when it does not; the contracts then stop on that body until someone changes the contract or the model. When the marker hit the wrong method, do neither: write the marker with its owner.
4. Never put a body on the list unread. No command does it for a changed body, and a note such as "looks the same" is not a reason.
5. A marker that the command reports as not in the lock's gems means that its contract does not apply to this lock. Read the new code before you add another form of the line.

`ruby verification/metrics/premises.rb` prints the counts, and `--check` holds the ratchet: bare markers, listed methods with no claim, contracts with no `RUN_TIME_VALUES`, and contracts with no `OBSERVED_BY` may only go down. Lower `premises.ratchet.json` in the change that lowers a count.

## Choose a verification command

| Task | Command or starting point |
| --- | --- |
| The layout, the counts of premises, and the shipped contracts against their folders, in seconds and without Lean | `bash verification/check.sh --fast`. CI runs it on every pull request, and all of `check.sh` once a day |
| Every test and Lean model under `verification/` that a plain checkout can check | `bash verification/check.sh` (it finds them: never add a line to it) |
| The methods to read after a lock changed | `ruby verification/dependencies/method_review.rb diff <Gemfile.lock> <cache>`. See [the review notes](../../../verification/dependencies/README.md#reviewed-method-bodies). |
| The premises by kind, and the ratchet | `ruby verification/metrics/premises.rb` and `ruby verification/metrics/premises.rb --check` |
| One Ruby test file | `bundle exec ruby verification/returns/projection_test.rb` runs the projection tests. Use the same command with a contract test file. |
| Dependencies from a locked archive closure | See [the archive conformance recipe](../../../verification/dependencies/README.md#checking-a-locked-archive-closure) for the inventory, JSON entry-point plan, and command. |
| Static check of another Rails application | See [the portable check recipe](../../../verification/pipeline/README.md#static-evaluation-on-another-rails-application) for the required cache and optional dependency bundle. |
| One dependency method, end to end | `bash verification/web/status_code_check.sh <cache> <new output directory>` checks `Rack::Utils.status_code`: archive digest, observation, Lean certificate, and the Steep diff on the same callers. See [the notes](../../../verification/web/README.md#status-codes-from-rack-symbols). |
| Model-reader inference example | [The contract](../../../verification/contracts/gems/activesupport/reader_expressions/reader_expressions.rb), [Ruby conformance](../../../verification/contracts/gems/activesupport/reader_expressions/reader_expressions_conformance.rb), and [Lean model](../../../verification/contracts/gems/activesupport/reader_expressions/ReaderExpressions.lean) show how to keep a nullable failure visible while recovering the normal result. |

## Share evidence with an oracle or a refactoring validator

- Give a one-sentence claim, its prerequisites, and the unresolved cases.
- Include the source revision, locked gem and platform, method owner and instance or singleton kind, source span or digest, relevant Ruby and emitted RBS, and the conformance command.
- Share the Lean theorem and generated certificate, the recorded Ruby behavior, and the checker results as distinct evidence. Include a passing control and a runnable failure or unsupported case.
- For an edit, include the actual before-and-after Ruby and RBS. Identify which recovered type premises the receiving validator must check and which runtime observations its preservation claim needs.
- Report coverage before and after, along with checks that still need evidence. Share the targets' results with the pinned commit. Keep reports on other applications local.

## Check the generator across stages

Run `bundle exec ruby verification/lean/selection_test.rb` after changing
candidate selection, withdrawal or emission. See the [scope](../../../docs/verified-rbs-generation.md#current-scope).
A registry overload or a method moved to a model interface may differ
from the selected type. Account for that path separately before claiming
direct emission coverage.

When changing the coverage report, run the summary as the scheduled jobs
do, with `bash verification/metrics/coverage.sh /tmp/shop-summary.json`.
Check the status in that file. The script deliberately returns successfully
on a failed measurement so that other KPIs can still publish.
For kept shipped-off runs, replay `ruby verification/metrics/coverage_summary.rb check TARGET.json`
on the final attached document. Require the app comparison and, for
CodeTriage, the common shop comparison too.

## Read the Registry result check

In the verified RBS report, `registry_results` overlaps `registry`. Only the subset
listed in `registry_shapes` also enters `verified`. Never add
the two counts. To test return preservation, mutate a later overload while
leaving the first intact. Dropping one of several overloads with the same
result tests completeness, which the result projection cannot establish.
For a multi-arm rule, also remove the middle record arm while keeping the
first and last returns intact. Expect RegistryShape.checkAll to fail and
RegistryResults.checkOn to pass. Compare generated keys before and after
on the same fixture and keep interface-only keys out of the direct check.

For record interfaces use the freshly measured Writer output. Its call
inventory may differ from the committed fixture. Change the class include
without touching any method, confirm the definition inventories still
match and expect RecordEmission.checkOn to reject the wrong owner.

For update_columns distinguish a real touch column from the Rails touch
option. Test an override before another column so moving the field to the
end is observable. Narrow the keyword arm alone on a record interface:
the route and result should pass while the ordered shape fails.

For lookup replay, compare remove_method and undef_method on an
inherited method. Public method enumeration alone misses the blocking
slot. Replace a body on the same owner to test definition identity.

Materialize a synthetic receiver's singleton class before recording a
bound Method for reuse. Test rejection and exceptions after an override
and require an empty cache in both cases.

When replaying static lookup, compare the entire ancestor prefix as
well as the winning owner. Include both a single multi-argument include
and separate calls. Keep executable fixtures fixed inside the test.

For shared includes, exercise crossing duplicates and a duplicate in
the superclass. Check the winner when one branch overrides the shared
method. Deduplicating an expanded array can silently change that winner.

For mixed include/prepend, test both declaration orders. Compare the
full prefix including duplicate owners and a synthetic super trace.
A matching first owner alone cannot establish the continuation.

For super invalidation, hold the first Method fixed. Replace a later
body on its existing owner, block a continuation and edit a body past
the terminal one. Only the last edit should preserve that cached path.

For super argument replay, compare ordered values as well as arity.
Use distinct tokens and include a repeated argument, a permutation,
bare super and super(). Keep the terminal array in parameter order.

For default forwarding, give parent and child different defaults and
reverse their keyword declaration order. Include omitted and explicit
nil values. Separate positional arity, missing and unknown keyword errors.

For dependent initializer defaults, capture parent locals on the call
event. Compare an untouched fixture with a separately instrumented
default log. Keep name IDs distinct from local indices and explicit
nil distinct from omission.

For constructor contracts, check each default source against its destination.
Use args.length in Ruby witnesses. Array#one? drops nil and false from its count.

Count generated signature matches, supported source shapes and checked
certificates separately. Keep renderer controls outside app totals.

For initializer copies, check the last writer against the entire ordered
body. Match positional arguments by index and keywords by name. Count
exit guarantees separately from lifetime invariants.

For post-initialization proofs, reuse the initializer's field indices.
Separate the proven frame property from the assumption that the effect
inventory covers all runtime writes on the selected receiver.

When composing reader proofs, share the constructor body and trace
across all field certificates. Test an unchanged result signature with
missing input evidence to guard against circular verification.

For a controller prefix, separate failure to reach the call from a
supplied nil. Check the assignment against the generated field type
without using that declaration as evidence for the expression.

For column proofs, separate absent rows, SQL NULL and decoder failure.
Check the actual catalog and exercise the model reader on synthetic
projections inside a read-only test transaction.

For proof impact tests, keep RBS fixed during source mutations and
include a changed candidate that verifies again. Explain invalidation
separately from evidence of a changed runtime result.

For destructive String rewrites, distinguish a match from a content
change. Check freshness, mutability and alias isolation separately, and
bind the proof to the exact message token and snapshot inputs.

For one-character substitution, test the empty filling for necessity.
Keep method-local certificates separate from snapshot proofs and include
a mixed batch where an unsupported site prevents full certification.

For change discovery, reconcile syntax-level call counts with mutually
exclusive exclusions and Lean-certified sites. Replay proposed byte
edits against the recorded source digest without executing target code.

Report conditional allocation contracts separately from resolved
dispatch and mandatory matches. Test reuse with String#to_s and check
Ruby identity independently of internal copy-on-write storage.

For dispatch-dependent ownership, compare definition identities with
a clean matching interpreter. Label synthetic traces separately from
application observations and test a singleton override surviving to_s.

For authorized Lobsters runtime replay, use runtime_dispatch.rb with
two fresh test exports. Capture core identities before RubyGems and
reject incomplete traces even when another gsub occurs on the same line.

For caller evidence, compare the producer return and callee argument
by identity within each boot. Scope normal return contracts to that
handoff and test an intervening copy with equal contents.

Use direct_inputs.rb for conditional positional propagation. Count
argument occurrences separately from observed runtime handoffs. Check
the Enumerator overload of gsub and shifted argument positions.

For local_inputs.rb compare direct and local sites with identical
producer filters. Separate observed branch merges from fixture cases
and check that an unknown overwrite kills an earlier fact.

For method_inputs.rb, report normal return summaries separately from
new positional arguments. Rebuild after changing a callee and check that
its dependent proofs disappear when one return arm becomes unknown.

Use return_gaps.rb to count all app/lib DefNodes and compare hypothetical
gains with Lean-checked summaries. Keep status overrides outside the
default redirect rule and test mixed-type branch rejection.

Use return_gaps.rb --control for a paired early-exit comparison. Keep
only live environments at joins. Test missing fallthrough coverage in
Lean and compare every previous method key and type after the scan.

Use return_gaps.rb --union to compare against control flow. Separate
nil-only bodies from nullable unions and caller occurrences. Test
widening and verify that an unknown branch cannot stand in for nil.

For nil_guards.rb separate non-nil reads from reads with an independent
String? premise. Scope destructuring evidence to its caller and test
that a possible local write or a continuing nil arm blocks reuse.

For truthiness, separate writes producing the tested value from subsequent
writes that invalidate it. Deduplicate reads by file and byte offset and
report finder provenance separately from exclusion of nil and false.

For Ruby ||, validate a changed or missing fallback summary. Separate
expression truthiness from the type of either arm and from method counts.

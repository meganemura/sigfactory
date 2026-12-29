# Core Ruby semantics and total Prism translation

A small first-order core language for Ruby with explicit `havoc` (`../lean/CoreRuby.lean`) and a total translator from `Prism::Node` to Core Ruby (`translator.rb`).

## Commands

- Compile the Lean model and verify axioms:
  `lean verification/lean/CoreRuby.lean`
- Run the translator and ivar checker tests:
  `bundle exec ruby verification/semantics/translator_test.rb`
- List all `Prism::Node` subclasses mapped conservatively to `havoc`:
  `bundle exec ruby verification/semantics/experiment.rb --havoc-nodes`
- Measure instance-variable retention on `test/fixture/shop`:
  `bundle exec ruby verification/semantics/experiment.rb --shop`
- Evaluate external counterexample case files (`CASES = [[id, expr, extra?], ...]`):
  `bundle exec ruby verification/semantics/experiment.rb --cases /path/to/cases.rb`

## Measure the external gates without changing inference

For the historical baseline, use a separate checkout of commit
`43d587734dbbd9899e8349f6d16fb2776fcf7c03` for the following command.
The external gates and their environment switches have since been retired.
Use an approved disposable copy with networking disabled and no secrets.
Prepare its bundle and enable `Sigfactory.infer_types = true` in its
configuration. Start from a fresh copy so a cached generation cannot skip the
gates. From the copy's root, with `root` set to this checkout:

```sh
export SIGFACTORY_ALLOW_BOOT=1
BUNDLE_GEMFILE="$root/Gemfile" bundle exec ruby "$root/verification/semantics/measure_gates.rb"
```

The JSON lines on standard error count the typed decisions at each gate.
They include singleton methods. Each gate sees the original decisions three
times, with no named assumptions, with library and Rails assumptions, and
with checker site types also available. Each pass reports its own denominator,
the assumptions recorded for matching rows, rejection reasons and wall time.
The whole run includes all six calls and is unsuitable as a timing control.
A gate with no typed decisions reports zero once and skips the checker.
This experiment does not establish the correctness of any rejected type or
the coverage of the final signatures. The separate `--shop` experiment above
counts files containing havoc and never compares a type with Lean.

The `kept_*` counts describe the existing gates. For example, a checker
answer of `::Integer` can keep a product type of `::Integer | nil`. The
external variable checker also omits the initial nil. These counts measure
neither exact type equality nor derivation coverage. Discard the whole run
on nonzero exit, including when the external checker failed.

## Derive a signature from the checked definitions

Run `bundle exec ruby verification/semantics/generate.rb` at the checkout root
with the compiler pinned by `verification/lean/lean-toolchain`. This builds
the Lean modules, follows calls from the dispatcher and provenance roots,
and writes `lib/sigfactory/core/derived.rb` and `sig/derived.rbs`. Unknown primitives, missing
definitions and unsupported instructions stop generation.

- `bundle exec ruby verification/semantics/render_shop_test.rb` reads Lean's
  rendered types with the RBS parser.
- `bundle exec ruby verification/semantics/control_derived.rb` changes the
  integer spelling in a private copy and requires a changed result.
- `bundle exec ruby verification/semantics/compare_derived.rb` compares the
  Shop and randomized plans. A refusal must agree as well as a positive answer.
- `bundle exec ruby verification/semantics/compare_probes.rb` builds both
  kinds of plans from Ruby sources in the probe definitions. This is a
  comparison of plans. It does not run the probes' observation expressions.

The variable rule keeps the initial nil. The older external observation
gate removes that member and can also keep a wider product type.
`DeriveRbs.lean` relates the derived type to values in the Core Ruby semantics
and specifies a spelling for the output. `DeriveShop.lean` constructs a
nonempty heap and executions of both rules. `ExpressionRules.lean` proves the
literal, assignment, common branch and immediate read rules sound in any order.
An immediate read of the same field returns the just-written value.
The rule does not drop nil from the field type. A writer call may dispatch
to an override and does not count as a direct store.
`DerivePlan.lean` supplies that composition to both dispatch paths. The proofs assume the runtime invariants,
library steps and any supplied site types stated in their premises. They do
not verify Prism translation, the compiler, the Ruby emitter, class name
resolution, the RBS parser, or correspondence with the actual Ruby VM.

### Observation during inference

After inference converges, `Workspace#core_observations` holds one row per
typed variable or return decision. The reader calls the generated checker
with no named hypotheses or checker sites. Each row retains the proposed
type, the derived spelling (if any), and the reason for the comparison.
Only an exact match after parsing the derived RBS counts as `same`.
Different spellings can denote the same type. A difference therefore needs
investigation. A missing query, singleton method or checker failure gives
no confirmation. These observations never modify a decision.

The Lean oracle and the gem share the translator and plan builder in
`lib/sigfactory/core/`. Comparing their answers tests extraction and plan
decoding. It leaves the shared translation and reach tables as assumptions.

### Measuring the derived checker

Run `verification/semantics/measure_derived.rb` in the tool bundle from
a disposable project copy, as for `measure_gates.rb`. Give it one mode.

- `matrix` measures decisions with no named hypotheses, with the three
  library and Rails hypotheses, and with checker site types also available.
  Each pass uses the same final decisions and source files. The
  output separates an answer from a match and records the dependencies
  of the answers. The elapsed comparison time covers both rules together.
- `on` runs the default comparison. `off` skips it in the same build.
  These measure the incremental cost after loading the gem. They share the
  same CLI, including loading the generated module. For a whole-command
  comparison against an earlier version, time both processes externally.

Use identical fresh copies and alternate which mode runs first. Compare
their final signature trees. Do not use the matrix run for timing or
include runs with missing decisions or checker errors in a success claim.

### Unreadable lines in the comparison matrix

Run `bundle exec ruby verification/semantics/unreadable_test.rb` for the
counting controls. In matrix mode `measure_derived.rb` separately translates
the same ordered files independently with no named hypotheses and with the three
library and Rails hypotheses. Neither pass supplies checker site types.
A site is a distinct translator marker, including host-specific markers.
A line is a distinct starting line in that ordered input. Multiple markers
can share one line. Counts by kind can overlap across kinds. Parse failure
invalidates a measurement. Totals describe the translator's input, which
can differ from the files on disk. No new premise is enabled by the count.

### Conditional line comparisons

Run `sigfactory assumed --derived --line-premises` to repeat the comparison
on the same decisions. The first pair of rows is unchanged. With `--json`,
the next pair has `conditional: true` and lists shared hypotheses once per
rule. The matrix repeats each of its three settings with this option.

Each name `H_line_preserves_types:path:line` assumes that all opaque steps
represented at that source line preserve the typing assumptions. Their
return values remain unknown. Multiple steps on a line share the name.
A missing location, parse failure or unresolved superclass stays opaque.
No line premise is proved here. A conditional match must never be counted
as an unconditional match or used to change the signatures.

### Checking a change before running tests

Run `bundle exec ruby verification/semantics/shop_change.rb` with the
Shop bundle installed. Two disposable Rails copies enable inference and
test checking. Only the second allows ShippingLabel#code to return nil.
The check must report both unsafe sends (one in the model, one in its
test) and neither safe navigation. Unrelated diagnostics must stay
identical. The command boots the fixture for facts and never runs its
test suite. Reading test sources for inference alone does not enable
test diagnostics.

Run `bundle exec ruby verification/semantics/line_change.rb` for the
separate one-line experiment on a minimal Ruby shop. It prints the line,
matches that require a frame assumption, matches for the same existing
types after replacing the opaque expression, and the remaining named
premises. The replacement is a control in the invented fixture. It does
not establish that the original expression was harmless. The result
measures a dependency of the checker, not a runtime call graph.

The Rails experiment also runs `sigfactory assumed --json` on the test
file. A call left to the test is listed in `test_premises`. It is a risk
that needs review, even if the usual check does not print it.

For two completed runs on the same paths and stable line numbers, save
the JSON lines from `sigfactory check --json --no-baseline` and
`sigfactory assumed --json` in each copy. Enable test checking in both.
Use the same scope and checker. Verify the exit statuses before comparing
the files. An empty output cannot distinguish a failed process from a
clean run. Then run:

```sh
bundle exec ruby verification/semantics/change_findings.rb \
  before.check before.assumed after.check after.assumed
```

The two lists show ordinary diagnostics and NoMethod entries from the
test premises separately. A moved line or changed message appears as a
removal and an addition. The comparison cannot determine whether the
application change caused an entry or whether a test will actually fail.

To compare the same inferred types in two reports, save the output of
`sigfactory assumed --derived --line-premises --json` on each revision
and run `bundle exec ruby verification/semantics/derived_changes.rb before.jsonl after.jsonl`.
A gain requires an opaque step in the original ordinary comparison,
a match under the old plan premises and an ordinary match for the same
type on the new revision. Checker site evidence is excluded. The report
lists prior plan premises and remaining ones by rule. These are shared
assumptions, not proof that every listed line affects every result.
Changed or missing types, new places and lost matches are separate.
Singleton methods are outside the comparison. To attribute a gain to one
edit, keep the environment fixed and vary just that line as in the fixture.

### One required positional argument

Run `bundle exec ruby verification/semantics/compare_arguments.rb` to
compare the generated argument rule with Lean. It enumerates all ordered
lists of up to three expressions drawn from eleven terms, including
unknown types, an instance variable read and a sequence. Each list
describes calls of one body with one required positional parameter.
The empty list, unknown argument types and conflicting types give no answer.

The premise of `writeArgument_sound` in DeriveArgument.lean is that the
actual argument belongs to this inventory. The theorem relates the RBS
spelling to the value of a successful Core Ruby argument evaluation.
Caller discovery, Ruby argument binding and coverage of external calls
remain outside the theorem. No application parameter is changed.

The source control in `argument_inventory_test.rb` reads one ordinary
definition and gathers direct sends with the same name across all input
files. It rejects visible indirect dispatch conservatively, including
aliases of the requested name and super calls in that method. Only an explicit
`H_all_callers_covered:<name>` premise enables a conditional answer.
The premise covers receiver resolution, indirect callers, code outside
the inventory and Ruby argument binding. No such claim is made for Shop
as a whole. This control is independent of the shipped inference rounds.

Run `bundle exec ruby verification/semantics/shop_arguments.rb` for the
Shop source inventory. It counts every instance definition without an
explicit receiver that has just one required positional parameter and no
other parameter, including duplicate names. A missing direct send does
not establish that there is no caller. These counts do not measure all
application parameters or compare against signature files.

### Conditional library results

`bundle exec ruby verification/semantics/compare_library.rb` checks a
synthetic Integer result on external calls. The result key represents a
resolved application of a signature at a locked version. It must match
the call and belong to the named assumptions. A frame guarantee alone
does not constrain the result. The Lean theorem assumes the contract
holds for the library step. It does not establish how the signature was
chosen or verify a gem implementation. This experiment writes no types
to an application.

The same command reads the installed RBS core declarations for String
length, size and bytesize. The key includes the RBS version, file digest,
declaration location, receiver class and method name. Each method is
checked with no premise, its own premise and the other two premises.
Only a single exact zero-argument Integer signature is eligible. Owner
selection and the implementation's compliance remain assumptions. The
declaration is never used to certify the running interpreter.

### Overlapping reasons for refusal

Run `bundle exec ruby verification/semantics/shop_guards.rb` to inspect
each top-level guard independently on the Shop application sources.
The denominator counts queries in the plans, including queries that
have no inferred type to compare. Reasons can overlap. A later refusal
means the initial predicates pass but the checker emits no spelling.

The optional `--literal-parent-control` replaces the dynamic superclass
expression in an in-memory copy of Parcel with Data. This changes the
program, including which methods it inherits. The control isolates a
translation obstacle. Its answers never count as evidence for Shop.

### A parent premise on the original Shop sources

Run `bundle exec ruby verification/semantics/shop_parent.rb`. Only the
fixture's exact Parcel parent expression is eligible. The experiment
assumes it builds a fresh external class and that the reach and dispatch
tables and type invariants remain valid. It retains the parent spelling
and explicitly requires that assumption as an external step. Neither the
ordinary check nor the line comparison in the gem grants this premise.

The first controls remove one name at a time from the checker inputs
without rebuilding the translation. The last controls translate the same
sources again with fewer library premises. Removing a name from a fixed
plan alone cannot show that the translator no longer needs it. Every run
compares Lean and the generated checker. Answers are conditional plan
results, not counts of matches with inferred application signatures.

### From a caller to an instance variable write

A conditional inventory may also identify a direct write. This requires a
method body consisting solely of an ordinary instance variable assignment
from the required parameter. The location refers to one write, never the
whole instance variable. Other writes and the initial nil still matter.

`argumentGivenSound` proves the Core Ruby checker premise for a variable
when every reachable annotated write has a matching inventory and every
successful evaluation of its RHS comes from that inventory. The latter
condition quantifies over Core Ruby evaluations. The source shape alone
cannot establish it. In particular the ordinary translator models a local
read as a literal named `unknown`. Do not annotate that placeholder with
the inventory answer. The source experiment leaves the plan unchanged.

Run `bundle exec ruby verification/semantics/direct_write.rb` for a separate
specialized Cart plan. With explicit coverage, a single literal argument
and a direct copy, `directWrite_simulates` shows that the abstract literal
write can produce the same value and heap update at method entry.
The control keeps initial nil and refuses a second opaque write. This
simulation covers one step. It does not establish coverage of Ruby calls.

### Shop constructor contracts

Run `bundle exec ruby verification/semantics/shop_promises.rb`. The RBS
parser locates the hand-written Integer parameters for Money and TypedId.
Each conditional plan assumes that the corresponding parameter really is
a Core Ruby integer at entry, including calls from outside the app. The
fixture checks the exact direct copy and models its write with
`copyAtEntry`. The contract is tied to a signature line. Neither parsing
nor this simulation proves that callers honor the contract.

The script prints every additional assumption, keeps nil in the answer,
checks that the other queries remain unanswered and removes the parameter
contract as a negative control. These specialized plans do not change the
regular translation or count as verified application signatures.

Run `bundle exec ruby verification/semantics/line_dependencies.rb` to fix
two unknown calls in both orders on four fresh copies. Each JSON line
reports the change from the previous step. `original_matches` measures
gains against the common starting point. Fixing the last expression first
introduces a typed decision for Cart#touch. Its later confirmation counts
only in the step comparison. The original price and label decisions still
need both edits in either order.

### Conditional parent inventory

`bundle exec ruby verification/semantics/compare_parents.rb` checks both
orders of the source files and both possible owners of a shadowed name.
The caller supplies an inventory of observed parent names per class.
When a single observed name is also a literal candidate declared in the
program, the experiment can build a separate conditional plan. Each
selected edge needs an explicit assumption identifying the file, line,
owner and parent. The assumption includes stable direct inheritance and
dispatch. Observing the nearest named parent once cannot rule out an
anonymous ancestor, reopening or a later change in name resolution.
Missing or conflicting observations keep the comparison unknown.
The ordinary checker and its line-premise mode never enable these edges.

### Reads with a known origin

Run `bundle exec ruby verification/semantics/compare_reads.rb`. A read
plan needs a separate `H_read_from_write:Owner:@field` for each query.
It assumes every read sees a value actually stored by a covered write
on that object. `deriveRead_sound` proves the emitted type holds for
such a read. It cannot establish that the object was initialized,
that no intervening writer changed the field, or that the translation
covers all writes. The result concerns reads only. It cannot replace
the type of the field at all program points.

The ordinary field check must succeed first. The read check then
examines the actual write expressions without accepting a checker site
as a type. A literal nil assignment remains in the union. The default
comparison never asks for this rule.

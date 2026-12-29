# Test receiver coverage

The return comparison used infer_types and check_templates. Keep a separate
product copy for this experiment. In each of the two approved offline bundles
add the test switch to the disposable configuration. Keep the private output
outside the checked tree.

~~~sh
export SIGFACTORY_CHECKER=scarp
printf '\nSigfactory.check_tests = true\n' >> config/sigfactory.rb
bundle exec sigfactory facts
bundle exec sigfactory rbs
bundle exec sigfactory checked ../withtests
bundle exec ruby /runbox/verification/experiments/table_closure/test_receivers.rb ../test-receivers.json > ../coverage.json
~~~

Mount test_receivers.rb and verification/targets/test_calls.rb at their
corresponding paths under /runbox. TestCalls uses the product's prepared
test sources, including setup blocks. The expected paths include even
unread Ruby tests. Suppress the percentage if the checker stops inside
a source, since a typed file can still have unchecked sections.

Use transitions.rb on the original and test-enabled copies. Count interface
types separately. On Writebook, enabling test inference changed five unknown
parameters to interface requirements, leaving 420 of 1,660 untyped. None
of those changes establishes a concrete class.

Campfire retained the same 3,452 slots. Twenty untyped parameters gained
interface requirements and one helper field lost its previous optional IO
type. That leaves 1,123 untyped and 163 interface slots. The helper's
assignment is now untyped. No extra class identity is claimed for it.

## Changes visible at existing test lines

Run test_pairs.rb on a prepared test-enabled root and its test-receivers.json.
The cohort requires explicit receivers, one simple named class, an exact
instance declaration, a single-line call, and an unambiguous match to the
booted source. It excludes many calls that a person could rename. Do not
divide the detected counts by this cohort to estimate coverage of all
renames. A different declaration after boot remains possible.

For each app, in a clean clone of that prepared directory at /runbox/rename
in the offline environment, run the following with the Ruby scripts mounted
together at /runbox/tools. Keep private reports outside the checkout.

~~~sh
export SIGFACTORY_CHECKER=scarp
bundle exec ruby /runbox/tools/rename.rb
~~~

The checker sees the same test sources on three passes. Keep the generated
RBS first, add the new declarations alongside the old ones second, and
replace the method names in the original definitions on the third pass.
This simulates a change to the app's public signatures. It does not run
an altered application or claim to prove dynamic failure. Count newly
missing calls by file, line and method name, and separately count new
NoMethod diagnostic lines. Restore the private signature tree afterwards.

## Conditional response reads

The baseline groups a call by the last untyped link of its scarp receiver
chain only if exactly one call has that span and names the exact integration
runner declaration. These groups can include multiple calls on one answer.

For the matched runner in Rails 439aad5ac9b0, see actionpack/lib/action_dispatch:
testing/integration.rb:133,164-166 for the reader and initial nil,
243-330 for processing and construction of the response, 379-400 for
session replacement and removal, 401-459 for request delegation,
501-504 for copying and 521-529 for forwarding. In testing/test_response.rb
lines 11-14 the constructor returns a subclass of Response. Lines 48-55
expose parsed_body and response_parser. Their results remain untyped.

Restrict the experiment to literal bare response reads after a direct
request in the same statement sequence. Require matching declarations
at both ends. A request inside a conditional cannot establish the next
read. A reset, switch of session, dynamic send, local write, nested block
or loss of linear control flow stops the scan. This is a filter. It does
not rule out effects of an intervening helper or alias. The remaining
premises are ordinary dispatch to the locked implementation, a completed
request that stored a TestResponse and continuity of the session and
response through the read. A helper that invokes reset! is a counterexample
to continuity even if its name does not mention the session.

Use a separate copy at /runbox/response in the same environment.
Run response_trial.rb as for rename.rb. Compare the three exported reports
with response_report.rb in original, control, request order. The stand-in
reader has exactly the same width as the original and is used only in
static analysis. The control keeps the result untyped. Check the original
and control for displaced calls or diagnostics before attributing a gain
to the type. response_probe.rb substitutes an absent method at the same
column of eligible calls to measure detection at the precise location.
These derived call counts depend on the response premise. They contribute
no new unconditional result, parameter or field slots.

## Paired results

| Application | Files | Calls | Typed | Untyped | Interface | Errors | Partial files |
|---|---:|---:|---:|---:|---:|---:|---:|
| Writebook | 85 | 8383 | 7112 | 1068 | 7 | 196 | 0 |
| Campfire | 160 | 14874 | 11905 | 2449 | 19 | 501 | 1 |

Neither run missed a whole file. Writebook starts at 84.84% typed.
Campfire has one incomplete file throughout. A typed call can still
return untyped. These counts do not measure the completeness of signatures.

Run bindings.rb with the prepared root, test-receivers.json,
control-test-calls.json and changed-test-calls.json. Join by both ends
of the source span and the original name. Inspect every typed call whose
original declaration belongs to the selected signatures, including calls
with a more complex receiver type than the initial selection allows.

| Application | Edited methods | Initial sites | All matching sites | Missing | Changed declaration | Control unchanged |
|---|---:|---:|---:|---:|---:|---:|
| Writebook | 15 | 90 | 90 | 90 | 0 | 90 |
| Campfire | 25 | 70 | 74 | 73 | 1 | 74 |

No new control diagnostic lines appeared. Campfire has 69 missing
calls in the initial group and four additional direct hits. One receiver
keeps its type but now resolves to the inherited declaration in Rails
439aad5ac9b0 actioncable/lib/action_cable/connection/base.rb:142.
Report that as a dispatch change for review. Equal signatures can hide
different behavior, as bindings_test.rb demonstrates with Shop.
The other three new Campfire diagnostic lines are argument mismatches
where the argument class lost a method required by the same structural
interface. They are separate indirect obligations. There are 90 and 76
new diagnostic lines respectively. The experiment does not establish
that every edited method is called at runtime.

The following initial trials used byte columns for matching. The corrected
character-column measurement below supersedes the last combined trial.

The integration reader accounts for 408 and 185 untyped calls by the
receiver-chain test. In the default pass, 109 reads in 22 Writebook
files and 53 reads in 13 Campfire files qualified. All 8383 and 14874
calls paired across passes. The untyped control changed no kinds or
diagnostics. The request pass gained 123 and 63 typed calls respectively.
Writebook had no new diagnostics. Campfire had two new NoMethod reports
on indexing an optional cache_control. Count these as false alarms under
the normal initialization premise below. The direct probe detected 109/109
and 50/50 deliberately absent messages respectively, with zero hits
in the controls and zero extra probe reports.

Protocol.lean proves the read rule for an abstract trace with arbitrary
initial state, successful requests, preserving steps and barriers. It
does not prove that a Ruby call preserves the state. The hidden-reset
example distinguishes a classified trace from the actual execution.

Pass --locals to include simple local assignments while rejecting nested
writes. Pass --initialized to additionally project the outer Hash on
TestResponse only in the proposed signatures. This assumes the normal
constructor and no replacement of the stored field. In the same actionpack
tree, testing/test_response.rb:11-14 delegates to new, http/response.rb:196-217
calls prepare_cache_control!, and http/cache.rb:271-291 builds a fresh Hash
and stores it. The reader is at http/cache.rb:179. No key or value type
is inferred. response_sources.rb checks all four file digests against
the sources reviewed in both bundles. A digest does not verify dispatch.

Including local assignments selected 136 reads in 24 Writebook files
and 76 in 17 Campfire files. The gains were 154 and 95 typed calls.
All original calls still paired and the same two alarms remained.
Of the selected reads, 136 and 73 respectively had eligible direct
probes. All were reported in the request pass, none in the control.

With --locals --initialized, the paired gains are 154 and 97. Writebook
reaches 7266 typed calls (86.68%) and Campfire reaches 12002 with one
partial file. Neither app gained or lost any diagnostic by code, span,
message and header. All 136 and 73 probe sites still reported exactly,
with zero other probe hits. Both untyped controls remained unchanged.
The 251 gains are conditional, including the two indexing operations
on a Hash with unknown contents.

After switching the joins to character columns, the combined Campfire
pass selects 78 reads in 17 files. It pairs all 14874 calls and gains
99 typed calls, reaching 12004. All 75 absent-method probes report
exactly, none in the control, with no extra probe hits or changes to
original diagnostics. The partial file remains. Writebook selects the
same 136 reads. The combined totals are 253 conditional gains and 211
probe hits. Neither value is a count of proven slots.

## Setup fixture reads

Run nil_sites.rb first, then setup_reads.rb with testproject, the
test-receivers.json path and the indexed site file. In a separate
testproject copy at /runbox/setuptrial with test-roots.jsonl in the
parent, run setup_trial.rb under the same isolated bundle. Mount
setup_reads.rb, response.rb and nil_sites.rb alongside the driver.

Require a single field write in the file, a direct statement in an
earlier setup block and one literal Symbol argument other than :reload.
Match both DSL declarations, the helper on ActiveSupport::TestCase
and the exact optional receiver of the missing call. Exclude nested
blocks. The helper type is a premise. The rule does not prove that
the helper reaches a fixture, that the callback runs, or that a later
callback or helper leaves the field intact. The shadow method projects
the value only at the selected expression. The control returns the
original optional type. Compare diagnostics by code, file and location.

For Campfire, minitest 6.1.0 lib/minitest/test.rb:17,142-150 sends
setup hooks before the test on the same object. For Rails 439aad5ac9b0
see activesupport/lib/active_support/testing/setup_and_teardown.rb:40-41,
91-94 and declarative.rb:16-27 for callback registration, execution
and test definition. Under activerecord/lib/active_record see
test_fixtures.rb:341-346,357-385 for lookup, caching and the single-record
path, fixtures.rb:848-857 for the finder and relation/finder_methods.rb:133-135,
152-154 for the raising lookup. Normal dispatch, correct fixture classes,
cache contents, callback completion and continuity are required. A
successful find is different from last on an empty relation.

With the test-enabled Campfire bundle, the direct rule chose 27 reads
in nine files fed by ten setup assignments. The control changed no
diagnostics. The conditional pass removed those 27 reports but uncovered
ten new ones. Eight were on locals and two on chained expressions.
All ten traced back to first or last on a collection. Keep the possibility
of an empty collection. See Rails 439aad5ac9b0 activerecord/lib/active_record/
relation/finder_methods.rb:196-208,231-244 for the distinction between
an optional result and the raising alternatives.

Use --assertions on both setup scripts for a second pass. In the same
activesupport tree, testing/assertions.rb:127-145,190-192 calls the
expression before and after the assertion and delegates the negative
case. Lines 361-362,56-57 yield the test block. Lines 416-424 retain a
callable. Include the direct first-argument lambda and the attached block
only on an exact assertion declaration. Keep ordinary Proc invocation and
unchanged self as premises. Other callbacks remain excluded.

Run setup_report.rb with test-receivers.json, setup-control.json,
setup-fixture.json and a private destination. The two shadow passes have
one extra call per substituted field read. Their 14923 paired calls include
49 helpers. Do not add these helpers to coverage. The original and control
diagnostic multisets agree including messages. Of 51 missing calls now
typed, 49 were the targets and two were downstream times calls whose
arithmetic depended on a count. Eleven previously unchecked calls now
report missing methods on nullable values. Net diagnostic reduction is 40.
In a separate probe all 49 deliberately absent names triggered a report
at the edited position, with zero extra probe reports. One partial file
remains throughout. This does not establish that fixtures always exist
or that an application test would fail.

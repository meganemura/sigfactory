# Evidence and remaining obligations

[Caller changes](CHANGES.md) measures static checker behavior. This follow-up
uses the product CLI in separate offline copies on the same pinned versions.
Do not put a trial signature under sig/sigfactory. Use a new file under sig
in the disposable copy and keep the original baseline separate.

## Baseline with no extra declarations

Run `bundle exec sigfactory assumed --roots --json` on a fresh copy of each
product after generation, capturing both streams separately. Run
`ruby "$d/roots.rb" "$writebook" "$wlog" "$campfire" "$clog"` on the original
archived sources and captured JSON lines. Scope is the generated product
configuration. The joint scarp target used to probe callers is separate.

| App | Reported application | Reported library | Total open | Computed load sites | Fixed checkout routes |
|---|---:|---:|---:|---:|---:|
| Writebook | 32 | 85 | 117 | 6 | 2 |
| Campfire | 40 | 84 | 124 | 14 | 9 |

All rows have status open. The library lists share 80 sentences. This
is text equality only. Mixed app and gem obligations remain app reviews.
Even closing all library rows would leave more than the provisional 20
per app. Unseen paths and future handwritten claims can add obligations.

The fixed checkout analysis resolves each app's matching top-level require
calls to one existing Ruby file. It checks both the project's AppPaths and
the filesystem without running that file. The experiment assumes the real
checkout path at execution, ordinary File methods and ordinary require.
A script run via a different link need not resolve the same way. This is
why the default ComputedFiles analysis uses linked mode. The trial neither
drops these rows nor discharges the outside-code condition.

## One reusable source fact

The sqlite3 2.10.2 x86_64-linux-gnu gem is common to both locks. In
ext/sqlite3/database.c lines 1281-1283 and 1305 bind the zero-argument
changes method to SQLite3::Database. Lines 689-697 extract the handle
and return INT2NUM of sqlite3_changes. Lines 9-11 raise on a closed handle.
In Ruby 3.4.13 and 4.0.10 the installed ruby/internal/arithmetic/int.h
lines 37 and 43 map the conversion to rb_int2num_inline. Lines 233-245
specify Integer and select the small or large integer representation.
This verifies the normal result of the reviewed implementation, used by
140 and 154 reported subjects respectively. It does not verify that a
receiver always reaches this implementation or attest binary provenance.

Run `ruby "$d/evidence.rb" "$lock" "$roots" "$archive" "$installed_gem" "$int_header"`
for each installation. A lock entry, exact package digest, installed source
digest, Ruby header digest and unique matching premise are required. A
different source needs a new review.

## Record transfer

Use the two declarations from the private record experiment as the only
members of a handwritten class declaration. Regenerate with sigfactory rbs.
Run `ruby "$d/transitions.rb" "$baseline" "$trial"`. Compare by slot identity
before counting anything. Handwritten slots disappear from the generated
ledger. The four newly promised parameters and one refined result account
for the change from 1,660 to 1,655 generated slots. The original denominator
remains 1,660. Six other untyped slots in the same class acquired types,
including two nullable fields and their readers and a generic parameter
and result. One unrelated interface change is excluded from the benefit.

On the same source file, sigfactory check --no-baseline --json exited zero
with no diagnostics both with and without the promises. The raw scarp
difference is not a reduction in user-facing diagnostics. Run
`bundle exec sigfactory assumed --leaks` separately. The full run reports
five claims with possible leaks. Of nine leaks, four refer to the same
spread, four refer to distinct producer lines and one has no location.
The five source locations alone do not cover all the uncertainty.

Run `ruby "$d/transfer.rb" "$source" "$declarations"`. One simple route
covers four keyword pairs. The matcher checks identity of the local passed
from a producer through filter_map into a map with exactly one unmodified
keyword spread and matches each field type structurally. Transfer.lean
proves the abstract handoff and traces failure to either an earlier bad
record or a change to its fields. Shop exhibits both success and mutation.
This does not establish Ruby dispatch, a lack of intervening mutation,
the receiver class, or the producer contract. No product leak is removed.

## Conditional renderer trial

Move the disposable copy’s .sigfactory/results.json aside before this trial
to avoid reusing a cached answer. Run only inside the approved offline
environment with the same checker and configuration, using
`bundle exec ruby /runbox/renderer.rb rbs`. The script changes the analysis
in that process only. The trial assumes the installed renderer actually
handles the request with a truthy result and the nested operation renders
only the named partial. The archive has one matching controller site.
In turbo-rails 41afa4b3e4fb see lib/turbo/engine.rb:80-85 and
app/models/turbo/streams/tag_builder.rb:81-83,248-252,262-279.
In Rails 439aad5ac9b0 see actionpack/lib/action_controller/metal/renderers.rb:173-185.
A falsey response can fall through to ordinary rendering. The printer
must not treat every such keyword as safe. A second possible writer in
a mixed-in module remains untouched. Do not use the trial RBS in production.

## Five conditional returns as handwritten claims

On another fresh copy place changes.rbs under sig/experiment.rbs and run
`bundle exec sigfactory assumed --leaks --json`. In Campfire all five
claims had possible leaks. One test file was incompletely checked, so
five is a lower bound on reported sites. A checker error occurred at a
super call in a dynamically installed method. The group of four predicate
sites depends on the same receiver path. A separate string conversion
depends on an untyped reader. No observation here establishes either claim.

Use `ruby "$d/predicates.rb" "$copies/campfire" "$gems" "$ruby_sources" "$leaks"`
with the installed gems directory and Ruby 4.0.10 source root. This checks
the pinned implementation digests and the shape of all four bodies. The
following review covers the ordinary unmodified implementation.

* platform_agent 1.0.1 lib/platform_agent.rb:116-118 memoizes the parser
  result. An existing non-nil, non-false cache bypasses the parser.
* useragent 0.16.11 lib/user_agent.rb:17-28 parses products, and
  lib/user_agent/browsers.rb:25-51 selects the base collection or one of
  fourteen extensions. In lib/user_agent/browsers the literal browser
  results are apple_core_media.rb:9, edge.rb:10, internet_explorer.rb:19,
  itunes.rb:17, libavformat.rb:12, opera.rb:10, podcast_addict.rb:13,
  vivaldi.rb:8, wechat_browser.rb:8 and windows_media_player.rb:39.
  chrome.rb:10-16 and gecko.rb:8-18 select from string lists with fallbacks.
  base.rb:27-33 can return nil or the first product. playstation.rb:20-30
  also has a nil branch. webkit.rb:11-19 can call platform a second time.
* Ruby 4.0.10 string.c:12920 binds match? to the implementation at
  5187-5193. re.c:3903-3926 returns Qtrue or Qfalse on every normal exit.
  A nil browser does not reach that String method. Do not treat the browser
  itself as a guaranteed String or introduce a safe navigation shortcut.

A shared review must still justify the cached value, receiver identity,
ordinary lookup, stable accessors and absence of mutations or replacements.
The grouping records a common investigation. It does not remove four
obligations from the product's list.

## Response construction and controller delegation

Use response_lookup.rb with the prepared test project, the actionpack
root and the rack-3.2.9 root. The reviewed Rails revision is 439aad5ac9b0.
In actionpack/lib/action_controller/metal.rb:257-258 the controller
delegates headers to @_response. Lines 328-342 install the supplied
response during dispatch. In actionpack/lib/action_dispatch/http/response.rb
lines 37-45 select Rack::Headers on successful require, line 83 exposes
the reader and lines 196-203 allocate and populate the headers.
Rack 3.2.9 lib/rack/headers.rb:8 defines the Hash subclass.
A load error would select a different class.

All 67 Writebook and 71 Campfire classes in the lookup snapshot with
Metal in their instance chain resolve headers to Metal at line 258.
In both apps, Response and TestResponse resolve initialize, headers,
cache_control, prepare_cache_control! and cache_control_headers to the
five reviewed definitions in [Test receiver coverage](TESTS.md).
The source digests match in both installations. This checks the lookup
snapshot only. The supplied response, the successful require, ordinary
construction and no later replacement remain conditions. Keep the
library premise open, including all six subjects in each baseline.

## Withdrawing the contract sentences

Use the prepared test-enabled copy for this comparison. Write a private
configuration fragment from the pinned checkout.

~~~sh
ruby -r ./verification/targets/gamma_split -e 'print GammaSplit.withdraw("", GammaSplit.hypotheses)' > "$private/withdraw.rb"
~~~

In the isolated bundle make a fresh copy of testproject named testgamma,
change into it and run the following. Keep the fragment one level up.

~~~sh
export SIGFACTORY_CHECKER=scarp
bundle exec sigfactory assumed --roots --json > ../test-roots.jsonl
printf '\n' >> config/sigfactory.rb
cat ../withdraw.rb >> config/sigfactory.rb
bundle exec sigfactory rbs
bundle exec sigfactory assumed --roots --json > ../bare-roots.jsonl
~~~

Run withdrawal.rb with testproject, testgamma, test-roots.jsonl,
bare-roots.jsonl and a fresh output file in that order. Keep the full
paired ledger private. It includes both root lists. Keys use the target
slot ids, excluding database-only classes as in the existing metric.
This scope may miss source definitions outside the generated inventory.
The 188 sentences are those in the shipped contracts, including contracts
that do not apply. The remaining roots can include assumptions outside
this switch. Equality across runs gives no proof of independence.

| Application | Slots | Specified | Partial | Interface | Void | Untyped |
|---|---|---:|---:|---:|---:|---:|
| Writebook | Results | 847 | 34 | 0 | 87 | 174 |
| Writebook | Parameters | 108 | 17 | 66 | 0 | 191 |
| Writebook | Fields | 76 | 5 | 0 | 0 | 55 |
| Campfire | Results | 1612 | 72 | 0 | 146 | 498 |
| Campfire | Parameters | 200 | 9 | 163 | 0 | 420 |
| Campfire | Fields | 115 | 12 | 0 | 0 | 205 |

These are the test-enabled counts before withdrawal. Partial flags a
typed answer spelling untyped, void, top, ::Object or ::BasicObject in
the expression. Specified means the remaining typed answers passed
only this text filter. It makes no claim of precision or proof.

## Source reconciliation

Run source_slots.rb with the test-enabled directory and a new private
JSON output path. The one-way comparison scans app, lib, test and spec
Ruby files. It follows explicit class and module nesting, simple self
methods, singleton classes of self and named parameters. It withholds
field ownership across blocks and excludes singleton fields. A lexical
key is only a lead. Inheritance, mixins, dynamic definitions and template
code need separate ownership checks.

| Application | Files | Lexical results | Named parameters | Fields | Missing keys by kind |
|---|---:|---:|---:|---:|---|
| Writebook | 202 | 610 | 335 | 83 | 8 results, 6 parameters, 8 fields |
| Campfire | 350 | 1062 | 670 | 192 | 27 results, 13 parameters, 19 fields |

There were no repeated lexical result keys. Unresolved occurrences
include 21 and 41 definitions, 38 and 58 parameter nodes and 139 and
827 field occurrences respectively. These cannot be added to the slot
counts. Seven and 26 missing result keys are initialize. A constructor
signature giving void does not describe the last value of initialize.
One other instance method in each app reopens a framework class.

Run block_entries.rb with the prepared root, unpacked Ruby source and
a fresh private JSON file. Four and twelve absent parameter keys are
named block parameters. The ledger records only the initial materialized
value, Proc or nil. A reassignment can change that value immediately.
The forwarding proxy instruction, whether a block is required, accepted
arguments and the type it returns are outside this claim.

| Reviewed source | Ruby 3.4.13 | Ruby 4.0.10 |
|---|---|---|
| insns.def, initial getblockparam | 103-122 | 103-122 |
| vm_insnhelper.c, absent handler and conversion | 547-565 | 543-561 |
| vm_core.h, tag, existing Proc and capture | 1669-1684, 1801-1805, 1850-1853 | 1774-1789, 1906-1910, 1955-1958 |
| vm.c, capture and allocation | 1161-1181, 1446-1485 | 1310-1330, 1641-1680 |
| proc.c, allocation and Symbol conversion | 119-123, 716-726, 1527-1556 | 119-123, 878-888, 1694-1724 |

The digests in block_sources.json bind this review to both source trees.
Valid VM tags, ordinary Proc allocation, intact Symbol caches and the
installed build corresponding to the source remain prerequisites. No
Lean proof or completed block signature is credited.

## What the test switch leaves for review

Run nil_sites.rb on testproject, test-roots.jsonl and a new output path.
Keep the original ledger. The index covers only missing-method premises
of the indicated format. It requires one message at that line, column
and name. It records a possible shared question about presence for a
local of the same reported type, in one straight sequence after a direct
assignment. No assumption of presence is made. A helper could retain a
binding and mutate a local. A method can be missing even on a non-nil
receiver. Repeated queries are never identified by method name.

Writebook has 183 application and 85 library roots with tests on. Of
151 missing-method premises in tests, 145 mention nil. The 79 local
reads include 71 assigned in the recognized sequences at 32 assignments.
That leaves 39 repeated checks of presence if the frame holds. Retain
all 66 nullable call receivers as individual obligations.

The other six concern URI schemes. In the locked uri 1.1.1 sources
under lib/uri, common.rb:246-248 and rfc3986_parser.rb:134-136 lead to
common.rb:187-195 which selects the class by scheme. http.rb:89-94,
131-136 and https.rb:17-22 provide request_uri and origin on HTTP
and HTTPS. Even request_uri has a return without a value for an absent
path. A join with an absolute second URI can change scheme, as seen in
common.rb:273-275, rfc3986_parser.rb:138-141 and generic.rb:1124-1131.
Five parse results and one join therefore need input evidence. A nil
guard would not establish HTTP dispatch.

Campfire has 241 application and 84 library roots. The 201 test
missing-method premises comprise 96 nullable field receivers, 66 nullable
locals, 35 nullable calls and four other calls. Of the locals, 33 reads
share 21 recognized assignment sites. Use character columns for checker
locations and byte offsets for edits. Byte columns missed four sites
after multibyte text. All 201 now match the message in the source.

## Population changes on withdrawal

The ledger takes the union of both inventories and marks introduced and
removed slots separately. A removed row is a loss of coverage even if
no new diagnostic is emitted. Writebook goes from 1660 to 1177 slots.
500 disappear (456 results and 44 fields), and 16 parameters and one
field appear, all untyped. Of the original 881 typed results, 452
disappear, 320 become untyped and 109 become void. Of 81 typed fields,
29 disappear and 52 become untyped. Of 125 typed parameters, 40 retain
the exact answer, including four partial answers. The other 85 and all
66 interface parameters become untyped. The remaining root list has
37 application entries and one library entry. This is not a way to meet
the review target. Removing the information also removes checks.

## A rejected keyword type

Campfire's withdrawal pass changes a helper's keyword rest from unknown
to Symbol. The original inventory had identified a template passing an
unknown argument. A keyword rest type in RBS constrains each value. In
the original compiled view target, 11 calls resolve to this helper,
including five passing a Symbol under one key, one passing a Hash under
another and five without keyword arguments. Inspecting the source of
the six values is essential here.

Replay only the proposed keyword rest on the original signature tree
in the separate view experiment. One new ArgumentTypeMismatch appears
at the Hash, with no diagnostic removed. Reject the candidate. Removing
a template from analysis cannot justify a narrower argument type.

For a second trial use KeywordViews.members with the exact declaration,
method and optional named parameters. In a Shop example the shape is
`?mode: ::Symbol, ?data: { text: ::String }`. Preserve the first parameter,
block and result. Use KeywordViews.change at exact call starts from scarp
to replace the five literal Symbol values with integers in a separate
badkeys copy of viewprobe. Never execute the edited templates. Run the
same scarp configuration as the view comparison for each tree. Pass
keyword_report.rb the private list of [file, line, character column]
edits followed by these five JSON reports in order.

| Signature | Inputs | Exact edited reports | Other new | Removed |
|---|---|---:|---:|---:|
| Original | Original | 0 | 0 | 0 |
| Symbol rest | Original | 0 | 1 | 0 |
| Named | Original | 0 | 0 | 0 |
| Original | Edited | 0 | 0 | 0 |
| Named | Edited | 5 | 0 | 0 |

All reports cover the same 139 Ruby inputs including the view probes.
The named parameters are a caller-side proposal for these expressions.
They do not establish the complete public interface, downstream acceptance
of options, or the runtime behavior of unexamined callers.

## Campfire after withdrawal

The 3452 slots become 2276. There are 1182 removed keys (1125 results,
one parameter and 56 fields) and six new untyped parameters. Of 1684
typed results, 1125 disappear, 431 become untyped and 128 become void.
Four other results change from void to untyped. Of 209 typed parameters,
165 become untyped, one disappears, one loses the array element type
and 42 stay the same. All 163 interfaces disappear into untyped. One
previously untyped parameter gains the rejected Symbol type above.
Of 127 typed fields, 55 become untyped, one loses its Hash value type
and 71 stay the same, including nine partial answers. Another untyped
field gains an Array with unknown elements. Thus of the 117 typed
answers left, only 42 parameters and 62 fields both retain their exact
answer and pass the text filter. These remain subject to other premises.

The CLI lists 56 application and one library root after withdrawal.
Both apps retain the same library concern about reading a record as
loaded when an application may have stored a different value. Neither
withdrawal run reaches 20 reviews. Restoring a type requires checking
the same callers and retaining the full set of competing writes.

## Separate view interfaces from lexical keys

Use view_inventory.rb on the test project and the paired withdrawal ledger.
For every method of a generated _View interface require the unique RBS
member with that exact owner and name. See lib/sigfactory/signatures.rb
lines 696-699,8312-8319,8341 and overridden_calls.rb:35-39 at the pinned
base. Do not count these repeated view answers as separate source bodies.

| Application | Lexical matches | Generated view answers | Other inventory keys |
|---|---:|---:|---:|
| Writebook | 1006 | 452 | 202 |
| Campfire | 1865 | 1125 | 462 |

Writebook has 15 interface owners and 32 distinct names. Campfire has
26 and 45. Every generated view answer disappears on withdrawal. No
lexically matched key disappears. The other keys require their own
reconciliation. In the lexical population only, before withdrawal,
360 result, 94 parameter and 42 field answers pass the specified text
filter on Writebook. Campfire has 452, 184 and 70. This smaller population
also omits unmatched source sites, so it is not a completeness claim.

## A confound in the withdrawal experiment

Do not attribute every loss above to a semantic dependency. The raw
withdrawal statements themselves change analysis. Two sentences include
the name ERB inside a quoted string. Redefined.templates can return nil
when it cannot account for a name in a string (lib/sigfactory/redefined.rb
1068-1115). Then template? accepts any explicit receiver at 1018-1023
and runners at 914 can mark an ordinary run as a possible redefinition.
The reason names such a run for 455 and 875 rows respectively in the
unfiltered results files. The reason alone does not establish that
removing this one obstacle would type those results.

Run config_control.rb with the original withdrawal fragment and a new
private path. It writes only generated experimental input, with one
character escaped in each of two literals. Plain.withdrawn must read
identical ordered line and sentence pairs, all 188. config_control_test.rb
exhibits the effect on Shop.new.run and retains ERB.new(text).run.
This paired experiment does not justify excluding arbitrary strings
from a sound analysis.

Run config_replay.rb on the two test-enabled copies. The compared source
sets include app, lib, test, spec and config Ruby files and Ruby scripts
in bin. They exclude template expansion. Comparing definition multisets
by path, line and label changes only the classification of run calls,
one in 236 Writebook files and four in 398 Campfire files. The definition
counts go from 703 to 702 and from 1231 to 1227 respectively.

For a trace use a fresh /runbox/templatetrace copy in each isolated
bundle with the original withdrawal statements appended. Run
template_trace.rb under bundle exec with the same checker. The trace
records a digest and relative lines in the parsed tree for files with
template names whenever the template scan returns nil. It never records
an application return value. For the comparison generate signatures
in another test-enabled copy with the alternative fragment, changing
nothing else. Preserve both runs, including all removed slots.

## Private review index

Run review_index.rb with the application label, testproject, test-roots.jsonl
and a fresh private HTML destination. Keep the output out of version control.
This local document embeds each original CLI record with its ID, check,
location if supplied, and unmodified evidence under Original record.
Counts omitted by the CLI stay unavailable. It has no network dependencies.
Decoding every embedded record and comparing in ID order recovered all
268 and 325 records exactly. The sections are an index, not a reduction
of obligations. The inventory covers this CLI baseline only. The separate
experimental conditions and source gaps above are additional obligations.

## Matched configuration control

The traced repetition matched every raw-withdrawal slot answer in both
apps, including void and interface answers. Every distinct captured
ambiguous scan included the configuration among the sources mentioning
a template class. In a fresh configpair copy of testproject, append the
alternative fragment in place of the original, then run the same rbs
and assumed commands. Wait for generation before reading results.json,
which initially still contains the copy's baseline.

Run control_report.rb with the parent of testproject, testgamma and
configpair and a fresh private destination. It requires the installed
configuration files to differ only in the two spellings and verifies
all 188 parsed sentences and line positions. Compare every key in the
union. A match requires the same answer as before any withdrawal.
The counts below also exclude partial answers, void and interfaces.

On Writebook the raw 1177 keys become 1233. The 40 typed answers become
411 (311 results, 77 parameters, 23 fields). Across the three inventories
450 of 1677 keys differ between the two spellings. In the alternative
run 274 results, 69 parameters and 18 fields match the original and
pass the filter. Among lexical matches only, those counts are 193, 57
and 15, of which 193, 27 and 15 respectively were recovered by changing
the spelling. A match does not discharge a library assumption. In
particular three predicate results become optional and are excluded
from the identical-answer count. The raw comparison is a sensitivity
test, not an estimate of how many slots need the withdrawn sentences.

# Verified Findings

[Verified Ruby Development](verified-ruby-development.md) connects these findings to type generation, change analysis and refactoring.

A Verified Finding explains when a particular call fails. We reproduce
it, change one condition to check the explanation, and use Lean to verify
the reasoning from explicit assumptions. The scope is the stated call
and environment. A production request reaching it is a separate question.

| Finding | Direct call in CodeTriage b1041cb | Failure |
| --- | --- | --- |
| 1 | [Repo.new.repo_path](#what-fails-before-filejoin) | NameError before File.join |
| 2 | [Issue.new.repo_name](#why-does-issuenewrepo_name-fail) | NoMethodError on nil.name |

## Why does Issue.new.repo_name fail?

[Change 1](verified-changes.md) compares this method with the safe navigation edit.

[Issue declares belongs_to :repo](https://github.com/codetriage/CodeTriage/blob/b1041cb92c9dba6f7fc07f15d1bd1b6a8f429d80/app/models/issue.rb#L9).
Its [repo_name method](https://github.com/codetriage/CodeTriage/blob/b1041cb92c9dba6f7fc07f15d1bd1b6a8f429d80/app/models/issue.rb#L59-L61)
calls `repo.name`. On a fresh Issue, the association reader returned
nil and Ruby raised NoMethodError for name at line 60.

```ruby
issue = Issue.new
issue.repo_name                     # raises NoMethodError
# After rescuing on the same object
issue.repo = Repo.new(name: "sample")
issue.repo_name                     # => "sample"
```

**The foreign key was nil in both calls.** The second call used the
unsaved object already held by the association. Even a presence
validation at save time cannot establish a non-nil result for every
call on an unsaved instance.

| Pre-call evidence | Observed path | Result |
| --- | --- | --- |
| Fresh Issue, no cached association, nil key | Generated repo reader reloads, find_target? returns false, target is nil | nil.name raises |
| Same Issue, loaded non-stale target, nil key | Generated reader returns the exact assigned Repo | name returns "sample" |

Two runs on separate fresh instances produced identical
[traces](2026-12/20-nil-association.json) in the disposable CodeTriage
test checkout with PostgreSQL, Ruby 3.4.10 and Rails 8.1.4.1.
The control is an experiment. Whether the application should reject a
missing repo, allow nil, or require callers to supply one depends on the
intended contract. No failure on a production request or persisted row
has been demonstrated.

### What Lean checks for finding 2

[NilAssociation.lean](../../verification/lean/NilAssociation.lean)
models a single-key belongs_to reader and the subsequent Ruby send.
nil_iff and failure_iff characterize when this model can conclude nil
and NoMethodError respectively. fresh_failure uses the cold cache, nil
key, ordinary dot syntax, absent name on nil and BasicObject fallback.
assigned proves dispatch on a loaded object with the same key. The
returned string is observed. The model makes no prediction about a
database lookup or custom fallback.

The [checker](../../verification/targets/check_nil_association.rb)
matches the pinned model and schema digests and the parser's call site.
Only syntax and pre-call facts feed the two Lean instances. Replay
also requires the exact runtime events, error receiver, name, source
location and successful control. The trusted boundary includes the
probe, source-to-model translation, stable ordinary Ruby lookup, and
the correspondence of the Rails reader model to the recorded version.
The trace pins three Active Record source files. Lean does not execute
Rails or verify the entire Ruby VM.

### Reproduce finding 2

From the sigfactory root with the pinned CodeTriage submodule, project
bundle and Lean installed, replay the captured evidence offline.

```sh
bundle exec ruby verification/targets/check_nil_association.rb \
  verification/targets/codetriage docs/research/2026-12/20-nil-association.json
bundle exec ruby verification/targets/check_nil_association_test.rb
```

To collect new evidence, use a trusted disposable test copy at the
pinned revision with its bundle and PostgreSQL test schema prepared.
Set APP to its absolute path. The probe uses fresh in-memory objects
and never saves them.

```sh
root=$PWD
trace=$(mktemp -d)/issue.json
(cd "$APP" && RAILS_ENV=test SIGFACTORY_FINDING="$trace" bundle exec rails runner \
  "$root/verification/targets/nil_association_probe.rb")
bundle exec ruby verification/targets/check_nil_association.rb "$APP" "$trace"
```

## What fails before File.join?

[CodeTriage at b1041cb](https://github.com/codetriage/CodeTriage/blob/b1041cb92c9dba6f7fc07f15d1bd1b6a8f429d80/app/models/repo.rb#L216-L218)
defines the following instance method.

```ruby
def repo_path
  File.join "repos", path
end
```

On a fresh Repo in the Rails test app, calling `Repo.new.repo_path`
raised NameError for the bare identifier `path` on that Repo at line
217. The native join never ran. Adding a singleton method returning
"sample" to the same object let the expression return "repos/sample".
That change is an experimental control. It does not establish what path
the application should use.

A return type describes normal results. A method can have an inferred
String result and still fail while preparing a call. This finding is
separate from method coverage and the false-finding KPI.

## Proof boundary

1. The [probe](../../verification/targets/missing_argument_probe.rb)
   materializes generated attribute methods and captures defined methods,
   attribute lookup, dynamic response and the method_missing chain before
   the call. The lookup prediction does not read the exception.
2. [The checker](../../verification/targets/check_finding.rb) pins the
   source digest and uses Prism to distinguish the bare read from a local,
   instance variable, literal or explicit receiver. It checks the receiver,
   error class, missing name, line, fallback events and successful control.
3. [MissingArgument.missing_iff](../../verification/lean/MissingArgument.lean)
   characterizes failure in the model. Given successful prefix evaluation
   and no handler for the bare read, before_dispatch proves that evaluation
   stops there before the outer dispatch. The checker instantiates that
   theorem and checks the opposite control on the observed flags.

The [record](2026-12/20-finding.json) trusts the source parser, instrumentation,
stable lookup, ordinary Ruby evaluation order and the behavior of the
observed Rails fallback chain. It covers a direct invocation in this test
environment. We found no explicit call on a Repo receiver in app or lib.
Controller calls named repo_path may refer to Rails route helpers. No
production request path or impact on current CodeTriage has been established.

## Replay

Use a disposable CodeTriage test app at the pinned revision with its
PostgreSQL test schema loaded. From the sigfactory checkout, APP points
to that app and TRACE is an unused absolute file path.

```sh
root=$PWD
(cd "$APP" && RAILS_ENV=test SIGFACTORY_FINDING="$TRACE" bundle exec rails runner \
  "$root/verification/targets/missing_argument_probe.rb")
bundle exec ruby verification/targets/check_finding.rb "$APP" "$TRACE"
```

With the pinned submodule available, replay saved evidence without a
running database using `bundle exec ruby verification/targets/check_finding_test.rb`.

## Why the loader is still a candidate

The earlier loader probe bypassed initialization with allocate. Calling
DocsDoctor::Loader.new("ruby/rdoc", "4.0.0") in this test environment
instead raised NameError for DocsDoctor::Loader::Ruby in load_parser.
We have no ordinary construction path to the missing extension read.

## Scan a Rails app

The first scanner searches app/models recursively for zero-parameter
instance methods on top-level classes whose only expression calls
File.join with a literal ASCII string followed by a bare identifier.
The probe requires a concrete Active Record model, a public method at
the parsed definition and the supported lookup chain. It constructs
fresh instances and runs application code, including callbacks. Use a
trusted disposable test app with isolated services and no production
credentials. Set APP and an unused absolute TRACE path as above.

```sh
root=$PWD
(cd "$APP" && RAILS_ENV=test SIGFACTORY_SCAN=1 SIGFACTORY_FINDING="$TRACE" \
  bundle exec rails runner "$root/verification/targets/missing_argument_probe.rb")
bundle exec ruby verification/targets/scan_findings.rb "$APP" "$TRACE"
```

To replay only the recorded CodeTriage scan with the pinned submodule
and Lean installed, run

```sh
bundle exec ruby verification/targets/scan_findings.rb \
  verification/targets/codetriage docs/research/2026-12/20-scan.json
```

Two candidates were found at b1041cb. Repo#github_url was skipped
before invocation because full_name has a generated reader. Repo#repo_path
passed the missing lookup, runtime, control and Lean checks. This
rediscovers the original finding and counts it once. Skipped sites
include unsupported receivers and probe errors and carry no guarantee.
A stale candidate list, mismatched evidence or failed verification
aborts replay. The source digest covers the candidate file only.
The trace, loaded code, database schema, parser and probe remain
trusted inputs. Replay cannot establish that a different deployment
has the same lookup behavior.

## General calls

Use the same isolated Rails test setup above with SIGFACTORY_SCAN=general
instead of 1. The replay command accepts both trace formats. For static
discovery alone, run the following from the project root after initializing
the four target submodules.

```sh
bundle exec ruby verification/targets/finding_candidates.rb \
  verification/targets/{campfire,codetriage,lobsters,writebook}
bundle exec ruby verification/targets/scan_findings.rb \
  verification/targets/codetriage docs/research/2026-12/20-general.json
bundle exec ruby verification/targets/scan_findings.rb \
  verification/targets/fixtures/argument verification/targets/fixtures/argument/trace.json
```

The scanner accepts an ordinary call on implicit or explicit self or a
simple constant. It checks the first bare positional read following zero
or more simple literals. The enclosing method still takes no parameters
and contains one expression. Safe navigation, blocks, splats, computed
receivers and earlier nonliteral arguments are outside this fragment.

The same Lean theorem applies to any outer name given an evaluated
receiver and prefix. Prism classification, stable ordinary constant
resolution, lookup snapshots and observed runtime behavior are assumptions.
The control installs a singleton reader that throws a private token.
Catching that token demonstrates that the argument was reached. It says
nothing about the success of later arguments or the enclosing call.
The real probe runs application code. Use only isolated disposable apps.

| Pinned app | Static sites | Evidence |
| --- | ---: | --- |
| CodeTriage b1041cb | 4 | Rails replay verified Repo#repo_path again. Readers exist for full_name, id and email. |
| Lobsters 264d589 | 10 | Static review found nine matching schema columns and ShortId's klass accessor. |
| Writebook 45422f2 | 1 | Page defines html_preview. |
| Campfire 8a58768 | 0 | No matching syntax. |

Only CodeTriage ran under Rails in this sweep. Static review cannot
certify the other applications. No additional real finding was verified.

For a positive example with a different outer call, the synthetic
ArgumentExample model uses the CodeTriage repos table. To regenerate
its trace, copy its model file into the disposable CodeTriage app/models
directory, run the general probe and retain only the ArgumentExample#preview
row under the general key. Both the later argument and render_preview
raise if reached. This case is excluded from the application counts.

## Multiple statements

The opt-in sequence scan only considers methods with multiple statements.
It follows an initial stretch of literal expressions, local assignments,
copies and reads of previously initialized locals. The target call may
stand alone or supply the right hand side of a local assignment. Literal
and initialized local arguments may precede the bare read. The first
unsupported statement blocks the scan. The scanner never searches past
an earlier call, branch, return or exception handler.

In MissingArgument.lean, sequence_spec proves by induction that evaluating
the steps in source order agrees with folding the initialization check
over them. A failed check means no certificate. The sequence_missing
theorem takes a successful fold, a name outside the initialized locals
and an absent lookup. It proves the same missing outcome for **every**
continuation representing later arguments, dispatch, assignment of the
result and subsequent statements. The replay constructs the intermediate
environment from the source and Lean checks the actual step order.
Prism's translation, stable lookup, ordinary receiver resolution and
effect-free literal/local evaluation remain premises. The proof does
not model arbitrary Ruby statements or prove request reachability.

Run from the repo root with the Shop bundle installed. The synthetic
Rails app uses its own in-memory SQLite database. The later argument,
outer method and following statement would each raise if reached.

```sh
app=verification/targets/fixtures/sequence
trace=$(mktemp -d)/sequence.json
(cd test/fixture/shop && SIGFACTORY_FINDING="$trace" bundle exec ruby "../../../$app/run.rb")
bundle exec ruby verification/targets/scan_findings.rb "$app" "$trace"
bundle exec ruby verification/targets/scan_findings_test.rb
bundle exec ruby verification/targets/finding_candidates.rb --sequence \
  verification/targets/{campfire,codetriage,lobsters,writebook}
```

For an isolated trusted test application use SIGFACTORY_SCAN=sequence
with the earlier probe command. Replay requires a matching sequence
trace. Single-expression traces keep their original interpretation.

The four pinned apps above produced one additional static candidate.
Writebook Page#plain_text assigns the result of rendered_html(markdown_source)
before converting it to text. Page defines markdown_source in the same
file at line 50. This is no evidence of an absent method. No new OSS
finding was counted.

## Earlier calls that preserve lookup

The readers mode extends the multiple-statement experiment to calls on
implicit or explicit self. Each reader must have a unique zero-parameter
definition directly in the same class body and return a literal or
an instance variable. An unset instance variable returning nil is still
a normal return. A result type alone cannot establish that a call returns
or that the next identifier still resolves the same way.

In MissingArgument.lean, reader_returns proves normal return with the
original lookup in this fragment. erase_readers lifts it by induction to
a list of calls interleaved with local steps. readers_equivalent proves
that evaluating the read using the post-call lookup has the same outcome
as replacing those calls with their local result steps. readers_missing
combines this with the ordered initialization proof for any continuation.
Raising and installing a method for the missing name illustrate why
normal return and unchanged lookup are separate obligations.

Ruby checks the owner and source location before invoking the model.
TracePoint checks the same receiver, actual definition and return order.
After each return the probe samples the later name again without
regenerating attribute methods. Replay requires every snapshot to match
the original, including the fallback chain. The theorem concerns the
modeled lookup of one name. It assumes faithful parsing and dispatch,
ordinary literal and instance-variable semantics on the test object,
stable runtime hooks and no concurrent changes. Snapshots alone cannot
establish these assumptions or rule out arbitrary Ruby effects.

From the repository root with the Shop bundle installed, run

```sh
app=verification/targets/fixtures/readers
out=$(mktemp -d)
(cd test/fixture/shop && SIGFACTORY_FINDING="$out/run.json" bundle exec ruby "../../../$app/run.rb")
bundle exec ruby verification/targets/scan_findings.rb "$app" "$out/run.json"
(cd test/fixture/shop && READER_OVERRIDE=1 SIGFACTORY_FINDING="$out/override.json" bundle exec ruby "../../../$app/run.rb")
bundle exec ruby verification/targets/scan_findings.rb "$app" "$out/override.json"
bundle exec ruby verification/targets/finding_candidates.rb --readers \
  verification/targets/{campfire,codetriage,lobsters,writebook}
```

ReaderExample#preview calls default_label, copies the result and calls
caption before missing_title fails on line 8. The override run prepends
another caption and must skip the site before invoking that implementation.
The fixture uses an isolated in-memory database. Replay its saved trace
with the same scan_findings.rb command and "$app/trace.json". For a trusted
disposable test application use SIGFACTORY_SCAN=readers. This mode reports
only sites that require the new rule. None matched in the four pinned
applications. The synthetic example does not increase the OSS count.

## Which missing proofs would unlock new sites?

[Static census at the four revisions above](2026-12/20-finding-gaps.json).
Reproduce from the checkout with initialized submodules. Omit --summary
to see every position, including its file, line and zero-based byte column.

```sh
(cd verification/targets && bundle exec ruby finding_gaps.rb --summary campfire codetriage lobsters writebook)
bundle exec ruby verification/targets/finding_gaps_test.rb
(cd test/fixture/shop && bundle exec ruby ../../../verification/targets/fixtures/association/probe.rb)
```

The unit is a bare identifier directly occupying a positional argument
of a Prism CallNode in app/models. Nested calls and multiple arguments
are counted at their own positions. This excludes local variables,
keyword values, explicit calls and receiver reads. Of 219 positions,
28 are outside methods and 65 are outside the supported owner/definition
shape. The remaining 126 occur in instance methods directly defined in
simple top-level classes. No application was booted.

| App | Positions | In scope | Scanner accepts | One barrier | Multiple |
| --- | ---: | ---: | ---: | ---: | ---: |
| Campfire | 33 | 6 | 0 | 0 | 6 |
| CodeTriage | 23 | 18 | 4 | 0 | 14 |
| Lobsters | 125 | 98 | 10 | 3 | 85 |
| Writebook | 38 | 4 | 2 | 1 | 1 |
| Total | 219 | 126 | 16 | 4 | 106 |

The census checks its zero-barrier positions against the union of the
general, sequence and readers scanners and fails on disagreement.
Acceptance only qualifies a site for further checks. The 16 include
the original Repo#repo_path. They are not 16 verified failures.

| Static restriction | First | Any occurrence | Sole barrier |
| --- | ---: | ---: | ---: |
| Method parameters | 59 | 59 | 0 |
| Enclosing expression or control flow | 39 | 90 | 3 |
| Unsupported earlier statement | 10 | 47 | 0 |
| Operator or unsupported call name | 1 | 66 | 0 |
| Receiver expression | 1 | 85 | 1 |
| Earlier nonliteral argument | 0 | 4 | 0 |
| Earlier bare argument | 0 | 2 | 0 |
| Recursive read | 0 | 1 | 0 |
| Safe navigation | 0 | 1 | 0 |

First follows the diagnostic order in FindingGaps.barriers. Any occurrence
counts each category once per position and overlaps. Sole counts the
optimistic gain from removing one category while holding the rest fixed.
A category can itself require several proof rules. The first unsupported
prior statement for the 47 affected sites was a call in 23 cases
(including six new calls), if/unless in 20 and an array in four.

All four single-barrier sites have contrary evidence for missing lookup.
Lobsters Search declares an attr_reader for searcher, both Story URL
helpers use the stories.url column, and Writebook Page defines plain_text.
These are static observations. No blanket exclusion was added.

### Next experiment with a different failure mode

Independently count the immediate bare receiver of the first call in a
zero-parameter instance method, allowing a first local assignment. Of 52
sites, 16 are single direct calls without arguments, blocks or safe
navigation. Two of these use an explicit belongs_to in the same class.
Both are in [CodeTriage Issue](https://github.com/codetriage/CodeTriage/blob/b1041cb/app/models/issue.rb#L59).
They share one potential cause. The issues.repo_id column permits NULL.

| Synthetic Active Record 8.1.4.1 case | Fresh Issue | Unsaved Repo assigned |
| --- | --- | --- |
| repo_name calls repo.name | NoMethodError on nil | sample |
| owner_name calls repo.user_name | NoMethodError on nil | alice |

Both controls keep repo_id nil. A foreign key alone cannot justify a
missing association. The standalone probe uses an isolated SQLite schema,
including the repo_name column, and loads no CodeTriage code. These are
hypotheses for a direct call on a fresh object, with no claim about
persisted data, user requests or a second verified finding.

The subsequent [application replay](#why-does-issuenewrepo_name-fail)
established finding 2 for repo_name. The owner_name case remains a
candidate and is excluded from the count.

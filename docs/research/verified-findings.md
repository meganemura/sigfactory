# Verified Findings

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

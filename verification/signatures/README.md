# Signatures

Experiment notes for this directory. See [the verification index](../README.md) for the layout and [the plan](../PLAN.md) for the current priority.

## Checking positional calls

Run `bash verification/check.sh` from the project root with Lean 4.36.0
and Ruby 4.1 with RBS installed. The check uses Lean's standard library.
It runs independently of a Rails boot and the gem's runtime.

[Positionals.lean](../lean/Positionals.lean) defines a call by how many optional
and rest arguments it supplies in addition to the required arguments.
For one overload and one method, `correct` proves that the checker returns
no witness exactly when the method takes every permitted argument count.
`minimal` proves that a returned count is the smallest counterexample.
The proofs quantify over arbitrary natural numbers.

[Conformance.lean](../lean/Conformance.lean) enumerates 48 shapes on each side. Each group
of required, optional and trailing arguments ranges from zero to two,
with and without a rest parameter. Trailing arguments need an optional
or rest parameter. [conformance.rb](conformance.rb) builds ordinary Ruby methods
for both sides, compares dispatch with the witness, and checks the verdict
against `FalseSignatures.refusals` using the target's actual parameters.
The source shape is constructed directly. This tests the Ruby implementation
on a finite corpus and assumes the extraction of shapes is correct.

The model excludes keywords, blocks, argument values and restrictions
inside method bodies. The next case is a method that receives keywords
as a positional hash. Omitting an optional keyword can leave a required
positional slot empty. A conformance should distinguish that from a required
keyword and from a method declaring `**nil`.

## Candidates

A candidate is one method type that sigfactory did not make, such as a line of an RBS collection.
[The plan](../PLAN.md#a-candidate-signature) has the design: a candidate is a hint, and it reaches the generated signatures only when a conformance on the app's gems saw it hold.

[candidates.rb](candidates.rb) reads the candidates of the files a run names, and writes the ones that held.
[candidate_conformance.rb](candidate_conformance.rb) calls each method in the bundle it runs in and prints what it saw.
[candidates_test.rb](candidates_test.rb) runs both on an invented library, with a wrong candidate that is dropped; `bash verification/check.sh` runs it.

A pipeline run takes the files in `SIGFACTORY_CANDIDATES`, a file or a folder of `.rbs` files, with a colon between two:

```sh
SIGFACTORY_CANDIDATES=/path/to/hints \
  bash verification/pipeline/run.sh test/fixture/shop /path/to/cache /path/to/new-output
```

The run then leaves `candidate_plan.json` (each candidate, and each file with its SHA-256), `candidate_observations.json` (what the conformance saw), and `candidates.rbs` (the signatures of the last stage, when a candidate was written).
`portable.json` holds one record a candidate under `candidates`, and the stage `with_candidates` is the check with them.
`checked/` keeps that stage. The stages before it do not read the candidates.

The conformance calls the method, on a new receiver, in a new empty folder, with no app and no database. So name files whose methods read. It loads the frameworks the lock holds and no other gem, so a candidate of another gem is dropped as `unreached` today.

This repository holds no candidate file: a gem's signatures stay outside it.
On the shop's gems, a file with these three candidates gives one `observed` and two `contradicted`:

```rbs
module ActiveModel
  module Validations
    def errors: () -> Errors
  end
end
module ActionController
  class Metal
    def response: () -> ActionDispatch::Response
    def request: () -> ActionDispatch::Request
  end
end
```

`errors` gave an `ActiveModel::Errors` in each of 4 calls, and is written on `ActiveRecord::Base`. `response` and `request` gave nil on a controller outside a request, so both stay `untyped`.

## Two texts that declare the same

A stage that moves into a contract folder is held to the bytes it wrote before.
That is too strict where several contracts add members to one class: the members are the same and their order is not.
[declared.rb](declared.rb) reads an RBS text into one entry per class, module, interface, constant, global, or alias, however many times the text opens it, with the members of each by name:

```sh
bundle exec ruby verification/signatures/declared.rb /path/to/output/model_queries.rbs
bundle exec ruby verification/signatures/declared.rb /path/to/old/model_queries.rbs /path/to/new/model_queries.rbs
```

With two files it prints each entry that the two declare unlike, the lines only the old one has after `-` and the lines only the new one has after `+`, and exits 1 when there is any.

It keeps the orders that change what a checker reads: the overloads of one method, the definitions of one method name (a later one may add to an earlier one with `| ...`), and the mixins of one class or module.
A member after a bare `private` line carries the word.

It reads the text alone and resolves no name, so it does not say that two texts check the same.
A move that is held to it is also held to the checker's diagnostics on the applications, which must not change.
[declared_test.rb](declared_test.rb) holds it to texts cut and dealt at random; `bash verification/check.sh` runs it.

## Count sites by declaration

For a prepared application, join a Rails inventory to the JSON array from
`project.call_files(project.checked_files)` with scarp. Prepare the checker
as for a frozen check, including the saved inference decisions. Reading the
generated signatures alone can give a different declaration for a call.

Run this inside the same isolated environment as the approved measurement,
in its disposable application directory, with the checker bundle selected.
Keep both the inventory and the report outside the application. Stream the
file data directly to the counter.

```sh
set -o pipefail
SIGFACTORY_CHECKER=scarp bundle exec ruby -I"$CHECKER/lib" -rsigfactory -e '
  project, = Sigfactory::CLI.new(stdout: $stderr).send(:prepare, frozen: true)
  abort "Could not prepare the project" unless project
  puts JSON.generate(project.call_files(project.checked_files))
' | ruby "$CHECKER/verification/signatures/rails_inline_calls.rb" "$INVENTORY"
```

A site counts once when a single declaration names a unique public entry.
Repeated identical declarations count once. Multiple possible declarations
or inventory rows count as ambiguous. Outside counts declarations without
a public match. Unresolved counts sites without a declaration. Built calls
are omitted. An untyped result is the literal return type `untyped` on a
typed call. Unchecked means the checker did not type the call or omitted
the result. The command fails on duplicate file paths, an empty file list
or incomplete call data. Check that the supplied list covers the desired
scope. The counts describe static sites. They do not measure runtime frequency.

When the inventory includes target revisions, `targets` counts matched sites
by body comparison for each commit. Missing comparisons count as `unreported`.
For matching bodies, `local_calls_on_same_body` counts a site once under
`review` if any reported helper differs, is unresolved or uses `super`.
Without a local call report it counts under `not_checked`. An empty list
or matching helpers give `no_difference_found`. Calls outside that search
still need review. Select the commit the application uses before interpreting
the counts.

With `--local-constants`, `local_constants_on_same_body` counts a matching
site once under `review` if any reported assignment has a status other
than `same_syntax`. An empty list or matching syntax gives
`no_difference_found`. Missing reports give `not_checked`. These counts
are independent of the helper counts. The same site can require both
reviews. Matching syntax does not establish the value of a constant.

For matching bodies, `untyped_results_on_same_body` counts sites whose
checker result is `untyped`. It groups them by the outer return type of
the Rails annotation. The groups are `untyped`, `top`, `void` and `other`.
Overloads that fall into different groups count once under `mixed`.
Missing or invalid annotations give `unknown`. Unchecked calls stay out.
Use these counts to choose what to read next. For example, `Array[untyped]`
counts as `other` even though the element type is unknown. A count does
not establish that the annotation is sound or would change a signature.

## Trace results reviewed against Rails inline comments

List the shipped contracts whose results came from reviewing an inline
comment. Pass a local Rails checkout to also read each annotation at its
recorded commit. The checkout must contain those commits.

```sh
bundle exec ruby verification/signatures/rails_inline_origins.rb
bundle exec ruby verification/signatures/rails_inline_origins.rb "$RAILS"
bundle exec ruby verification/signatures/rails_inline_origins.rb "$RAILS" "$TARGET"
bundle exec ruby verification/signatures/rails_inline_origins_test.rb
```

Pass a target Rails revision to compare each source method with the
definition at the same path and owner. The `comparison` object reports
the target commit, body comparison and annotation comparison separately.
An unchanged comment can accompany a changed body. A target method with
no comment is `unannotated`. A missing definition is `absent`. For a
unique match the report includes its line and types. Matching bodies
also get the local call and constant checks described below. These checks
do not establish the runtime receiver, alias or return type.

Each entry in `RailsInlineOrigins::ORIGINS` names the source method, the
full Rails commit, the shipped member and which part was adopted. Add
an entry when a review leads to a new contract. Leave out earlier
contracts that happen to agree. The annotation guides the review.
The shipped result still stands on the checked bodies and runtime
assumptions of its own contract.

To measure the contribution of these contracts in a verification run,
use the same facts, declarations and outlines in both calls. This
compares signatures before body inference.

```ruby
require_relative "verification/signatures/rails_inline_origins"

all = Sigfactory::Contracts.shipped
remaining = RailsInlineOrigins.without(all)
before = Sigfactory::Signatures.of(facts, declared, outlines, remaining)
after = Sigfactory::Signatures.of(facts, declared, outlines, all)
```

This only filters the array for that run. The shipped files stay intact.
Give each reviewed member its own contract so that omitting it cannot
silently remove a second typed member. Missing, duplicate or shared
contracts stop the comparison.

## Comparing Rails inline comments

Run the inventory against a local Git checkout of Rails. Use a fixed commit
for each input. The first revision supplies the annotations, the others
supply the implementations to compare. Keep the JSON outside the repository.

```sh
ruby verification/signatures/rails_inline.rb "$RAILS" "$SOURCE" "$TARGET" > "$OUT/current.json"
ruby verification/signatures/rails_inline.rb --previous "$OUT/current.json" "$RAILS" "$NEXT" "$TARGET" > "$OUT/next.json"
ruby verification/signatures/rails_inline_test.rb
```

The report records resolved commits and reads their blobs without executing
Rails. A change is a difference in the annotation, digest, visibility, kind
or corresponding contract at a path and method key. A move appears as a
removal and an addition. The comparison targets are independent of this
history. A missing target file counts as absent.

Each row lists the adjacent overloads or a trailing attribute annotation.
For a list of literal names, one attribute annotation applies to each name.
An accessor contributes both a reader and a writer, so count rows separately
from source comments. A list with a computed name stays unattached.
A union or intersection stays a single type in the generated result.
Attribute rows have no method body to compare and do not count as matches.
Check invalid syntax and unattached comments first. Visibility and owners
are lexical estimates. Calls that install methods dynamically, aliases,
reopenings and later overrides require separate review. The direct contract
list and the contracts on specific receivers are separate. Both are templates
before the application's gates run. An empty list does not rule out a type
from a generator. Matching digests include parameters and defaults but
exclude comments and formatting. Inspect callees, constants and actual
dispatch before using a match. This report emits no library signatures.

Pass `--local-calls` with one or more targets to inspect matching bodies.
For each target, `local_calls` lists possible calls on implicit or explicit
`self` with a definition in the same file and lexical owner on either side.
Depth counts calls from the annotated method. Each local definition appears once at its
shortest distance. Traversal stops at a difference, including a helper
found only on the target (`target_only`) or only on the source (`absent`).
An ambiguous source root is reported at depth zero.

A separate `super` entry identifies the **calling** method and counts the
extra hop. Check its runtime ancestor chain even if the caller matches.
For example, including a module in a class can change the next method
without changing the class's own definition. The report flags syntax,
including `defined?(super)`, and does not resolve that next method.

A block may change
`self`. Other receivers, other files, inheritance, constants and dynamic
sends can change the result even when this list is empty or all entries
match. These hints do not affect the snapshot history.

Pass `--local-constants` with targets to compare ordinary constant
assignments in the same file as each matching method. For example, a
method may still filter options with the same expression while the list of
excluded keys changes. Each entry gives the name, the source and target
line numbers and a status. `changed` includes syntax changes such as adding
`.freeze`. `source_only` and `target_only` identify a missing assignment on
the other side. Multiple candidates give `ambiguous`, and an unavailable
digest gives `unknown`.

The report matches names by spelling, including the parts of a qualified
name. It skips names with no ordinary assignment on either side. Check the
namespace, load order and subsequent writes yourself. `same_syntax` says
only that the two assignment trees match. Compound assignments, mutations,
dynamic writes and assignments in other files are outside this check.
The hints leave method comparisons and snapshot history unchanged.

### Check type arguments against core

Run `bundle exec ruby verification/signatures/rails_inline.rb --core-arity "$RAILS" "$SOURCE"`
to flag applications such as `Class[T]` when the installed RBS declares
`Class` with no type parameters. The flag records `rbs_version` and adds
`core_arity` to each row. The ordinary `invalid` list still reports syntax
errors only.

- `checked` counts applications of core instance types, interfaces and aliases,
  including nested uses. A singleton such as `singleton(Array)` takes no
  instance type arguments and is skipped. `unknown` counts applications with no matching
  core spelling. `skipped` counts signatures that failed to parse.
- Each issue gives the zero-based index in `types`, the absolute name,
  the number of arguments given and the accepted minimum and maximum.
  A parameter with a default is optional.

The check treats relative names as rooted at the top level. Check lexical
lookup and additional declarations in the actual bundle before drawing
conclusions. The report cannot validate Rails-specific types or infer the
result of a method from its implementation.

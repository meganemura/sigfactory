# Verified Changes discovery

Run from the repository root with one or more Rails checkouts. This
research tool scans Ruby files under app and lib without booting or
editing the targets. It requires the sigfactory bundle and Lean.

```sh
mkdir -p tmp
bundle exec ruby verification/verified_changes/discover.rb \
  verification/targets/{codetriage,campfire,lobsters,writebook} > tmp/candidates.json
bundle exec ruby verification/verified_changes/discover_test.rb
bundle exec ruby verification/verified_changes/owned_results_test.rb
```

## gsub_to_gsub_bang/v2

### Fresh interpolation

The [rule](gsub_bang.rb) inventories syntactic gsub calls, excluding
gsub! and indirect dispatch. A proposal inserts one exclamation mark
at the end of a selector in a single-expression method. The receiver
must be a fresh double-quoted interpolation of locals or instance
variables. Only fixed replacements and the one-character patterns in
[the comparison checker](../experiments/method_ast/substitutions.rb)
are supported. No target code is passed to Lean.

The [theorem](../experiments/method_ast/Substitution.lean) proves that
every filling produces the same returned contents and that mutation
spares previously live slots under freshness. We assume a mutable
unaliased receiver, compatible Unicode text and standard Ruby behavior.
The verdict is local to this expression. It says nothing about speed,
allocation count, whole-app equivalence or a need to edit the code.

### Method result

The [receiver pass](owned_results.rb) checks conditional allocation
contracts for strip, Regexp#to_s, join, a successful String slice,
delete_suffix and two-argument gsub. [Owned.lean](../experiments/method_ast/Owned.lean)
allocates beyond all previously live slots, with no publication and
an unfrozen result. It proves the returned reference is exclusive under
those semantics. A generic to_s can return self and gets no such credit.

Only two literal regex and replacement combinations currently get
expression-level edits. A trailing punctuation star can match the empty
suffix after strip. The reviewed regexp wrapper removal matches the
opening parenthesis of Regexp#to_s. The latter needs a unique literal
constant in an included module, recorded as a second file dependency.

These are conditional contracts. The tool does not prove CRuby internals,
constant resolution, lack of overrides or absence of escaped references.
It assumes standard dispatch, successful evaluation, ordinary compatible
strings and no intervening publication. Exclusive means no shared Ruby
object identity, allowing internal copy-on-write storage.

## Interpreting the JSON

Each rule reports its identifier, scope, theorem, premises and apps.
For each app, calls equals the candidate count plus all skip counts.
The first exclusion wins. A receiver category describes syntax alone.
A missing guaranteed match means some filling could miss in the
unconstrained model. Other skipped sites need different evidence.

A candidate carries the relative file, method, one-based line, match
evidence and a zero-based byte insertion offset. Verify the
SHA-256 of the original bytes before using an edit. For multiple edits
in one file apply them in descending offset order. Re-run discovery on the unchanged input tree for expression sites.
For interpolation only, recheck a proposed file pair with the following command.

```sh
bundle exec ruby verification/experiments/method_ast/substitutions.rb before.rb after.rb
```

Discovery reports independent candidates, so a file may contain both
certified sites and skipped calls. The comparison checker requires every
submitted edit to pass. Missing sources, syntax errors and failed proof
checks abort discovery. See the [four-app measurement](../../docs/research/2026-12/21-owned-results.json).

## Check dispatch premises for the three Lobsters sites

Supply a trusted clean CRuby executable matching the target's
.ruby-version. The executable runs only the synthetic core probe with
gems disabled. The target is read as source. This is an audit of
reference prefixes, not a trace of a running Rails process.

```sh
bundle exec ruby verification/verified_changes/dispatch_audit.rb \
  verification/targets/lobsters "$MATCHING_RUBY"
bundle exec ruby verification/verified_changes/dispatch_audit_test.rb
```

[OwnedDispatch](../experiments/method_ast/OwnedDispatch.lean) checks
definition IDs in order. IDs 1 through 5 are String#to_s, String#strip,
Regexp#to_s, String#gsub and String#gsub! respectively. Zero is a miss,
a negative slot blocks lookup and 9 is unreviewed. The four positions
represent conversion, producer, original substitution and edited
substitution. Regexp#to_s fills the first two roles with a single call.

The isolated replay checks the reference definitions. Applying the
theorem to a different runtime requires that all four lookup prefixes
still agree. For the title setter it also requires the plain String
input path. The source audit rejects selected conflicting declarations
but cannot rule out patches supplied by gems or runtime loading.

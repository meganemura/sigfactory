# Verified RBS Generation

Start here when changing how sigfactory decides which types to write.
The [research goals](goals.md) measure how much Rails code a developer can check
and rename with confidence. This work asks what justifies each generated type
and whether the generator discarded information it could have kept.

## Comparing inference with Core Ruby

With body inference enabled, `sigfactory rbs` compares typed instance
variables and method returns after the inference rounds settle. It keeps
the existing decisions. Run `sigfactory assumed --derived` to repeat that
comparison and restore the previous signatures afterwards. Add `--json`
for one record per rule with counts and individual decisions. This can
take as long as generating the signatures.

A successful answer includes `evidence` even if its spelling differs
from the existing type. It names the generated rule and the supplied
reach set for the canonical owner. The closure check concerns that
table. It cannot establish that every Ruby class is represented.
`ivarEvidence` ties the emitted union to initial nil and the reachable
writes. `resultEvidence` establishes the unique reachable definition and
the exclusion of method aliases targeting that set. These are necessary
facts about the translated plan. They do not identify a minimal set of
source dependencies. Unanswered comparisons have empty evidence.

The denominator includes every typed decision for that rule, including
singleton methods. The current comparison supplies no named hypotheses or
Steep site types to the derivation. The decisions being compared can still
come from Steep. A match requires the derived spelling to parse as an RBS
type and equal the existing spelling. For example, a write of an integer
can leave the variable with type `nil | ::Integer` because an earlier read
can see `nil`. That does not confirm a decision of `::Integer`.

For different spellings, `same union members` in the evidence means
both parsed types contain exactly the same alternatives, allowing
reordering, repetitions and optional notation. This does not increase
the exact-match count. The check accepts only absolute class names
without arguments, bool and nil. It does not resolve relative names or
perform subtyping. `sameArms_sound` proves that equal sets of keys
have the same meaning under any shared interpretation of those keys.
The parser and its conversion of optionals into unions remain trusted.

A singleton method, a missing query or a refusal is unconfirmed. A
`havoc` means that the translation includes effects the rule cannot
account for. A spelling difference alone does not decide which type is
right. The report concerns inferred decisions before writing. It does
not certify the complete generated signature tree.

[DeriveRbs.lean](../verification/lean/DeriveRbs.lean) relates values from
Core Ruby executions to RBS types and their printed form. The theorems
assume the stated invariants on the heap, library steps, reachability
and expression typing. [DeriveShop.lean](../verification/lean/DeriveShop.lean)
constructs executions satisfying the premises. The gem runs Ruby generated
from the Lean definitions. Translating Prism trees, building reachability
tables, compiling Lean to Ruby, parsing RBS and relating the model to the
Ruby VM remain outside the proof. See the [comparison commands](../verification/semantics/README.md)
for the checks on these boundaries.

### Comparing one edit

Run `sigfactory assumed --derived --line-premises --json` on both
revisions. The first two records are the ordinary comparison. The next
two assume that opaque operations at the named lines preserve types.
This assumption supplies no return value. Parse failures and unresolved
superclasses can still prevent a match. A conditional match is a question
for review. It never changes the signature.

For example, in the [one-line experiment](../verification/semantics/line_change.rb),
an opaque call in `Cart#touch` blocks both `Cart#price` and `Cart#label`.
Replacing it with `nil` in the fixture gives two ordinary matches while
the types of those methods stay fixed. The earlier report identifies a
limitation of the checker. It does not imply that either method calls
`touch` or that removing a call in a real application is safe.

Separately, a change to a result type can affect the tests. With
`Sigfactory.check_tests = true`, compare both `sigfactory check --json
--no-baseline` and `sigfactory assumed --json`. A call on a possibly
absent value inside a test can appear only in the latter. In the
[Shop example](../verification/semantics/shop_change.rb), a shipping
code that can now be nil puts the model's `upcase` in the check and the
test's `upcase` in the assumptions. Review whether the test can reach
the nil case. Neither safe navigation call needs that premise.

## Current scope

Start with `bundle exec ruby verification/lean/selection_test.rb`. The shop
comparison checks candidate and withdrawal decisions across the whole
observed table. [Candidates.verified_on](../verification/lean/Candidates.lean)
connects those decisions to exact output for direct definitions. The
original `verified` theorem requires exact correspondence for every key.

The comparison excludes registry-built argument overloads and methods
redirected to a model's `_Record` interface from direct emission checks.
It refuses partial overload assembly. Conditional premise applicability,
explicit contract withdrawal, ancestor dependency resolution, closed-method
and displaced-call checks, and singleton lookup are supplied by the Ruby
bridge. These are trusted inputs. Earlier fixture counts below describe the
original experiment before the shipped contracts expanded.

## Related project

[Rattle](https://github.com/anthropics/rattle) specifies the meaning of its
intermediate representation (MIR), trusts the translation into MIR and proves
that its backends preserve that meaning. Its [expression compiler](https://github.com/anthropics/rattle/blob/main/rattle/examples/exprc/README.md)
uses a small interpreter as the specification for what a Linux executable prints.

Our corresponding question is whether the signatures a checker reads make
exactly the claims allowed by the facts and contracts. A type describes a set
of possible values. For example, a reader must admit every possible result
under its premises. For a selection rule, we can also ask whether every
justified candidate survived. State that second claim relative to a specific
rule and candidate set. It says nothing about types we never discovered.

## What we can rely on today

| Boundary | Evidence and remaining assumptions |
|---|---|
| Running application to facts | Reflect observes a booted app. We rely on its coverage and on definitions remaining applicable after observation. |
| Library code to contracts | Reviewed bodies, runtime observations and conformance tests support the premises of individual Lean models. A model can omit behavior. |
| Candidates to surviving types | The initial table and full removal loop have general checker proofs and Ruby comparison tests. Expansion and evidence extraction remain trusted. |
| Surviving types to RBS | The emission checker compares parsed method definitions for initial candidates. We rely on RBS parsing, key extraction and the independent skeleton run. |
| RBS to diagnostics and renames | Steep and scarp interpret the files. Compare actual calls and refusals on the [targets](goals.md#target-applications). We rely on the checker and the refactoring tool. |

Lean checks the proofs in development. No application needs Lean.
The overall pipeline remains partially verified.

## First result — dependency withdrawal

Suppose press relies on crease, which relies on fold. If fold loses its type,
one round removes crease and the next removes press. An independent pair of
methods that rely only on each other can both stay. Removing everything would
satisfy the dependency rule but waste both types.

[Contracts.withdrawn](../lib/sigfactory/contracts.rb) reports one round of
losses. [Signatures](../lib/sigfactory/signatures.rb) repeats rounds and also
checks obstructions. To isolate the dependency rule, fix these inputs:

- The universe includes every expanded member passed to the helper,
  even rows with broken premises. A name outside that universe imposes no requirement here.
- Start with the method keys currently typed among those members. Use the
  same method key throughout. For multiple rows at one key, combine their
  `by` lists because any row can cause the key to be dropped.
- Ignore self references. For this first experiment leave the ahead lists empty.

[Withdrawal.lean](../verification/lean/Withdrawal.lean) defines closure
independently of the loop. A set is closed when every surviving key keeps
all its required dependencies. Each changing round shortens the list, so
the recursion terminates. The theorem `stable` identifies fixed points with
closed sets. Theorem `preserves` shows that a round keeps every closed
subset of its input. Thus `correct` proves both properties for every graph
and initial list.

1. **Soundness.** The output is a closed subset of the initial keys.
2. **Greatest subset.** Every closed subset of the initial keys is contained
   in the output. This uniquely determines the surviving set, even for cycles.

Theorem `accepted` gives both guarantees for any proposed output accepted by
the checker, ignoring order and duplicates. Two negative examples reject
keeping an unsupported key and dropping a supported one.

[The comparison test](../verification/lean/withdrawal_test.rb) runs the real
Ruby helper repeatedly on synthetic members and checks the survivors in Lean.
It samples graphs and includes the chain and cycle above. This leaves the
Ruby implementation, mapping to keys, diagnostic reasons, obstruction checks
and final RBS outside the proof. Neither closure nor a cycle establishes that
a library contract is true.

Run from the repository root with the [verification setup](../.agents/skills/sigfactory-lean-verification/SKILL.md).

```sh
lean verification/lean/Withdrawal.lean
bundle exec ruby verification/lean/withdrawal_test.rb
bundle exec ruby -Itest test/contracts_test.rb
```

## Second result — the full removal loop

The same [model](../verification/lean/Withdrawal.lean) now covers every
removal in `Signatures::Writer#contracted` after it builds the initial type
table. Use the exact type string selected for each key (the last successful
assignment for repeated keys). Combine the ahead entries from all matching
answers. At each round a surviving key must meet both the dependency rule
above and the following conditions for every entry ahead of it.

| Entry | Condition |
|---|---|
| Named class | The class is unknown or the writer can see the instance method on it. |
| Named module | The same method on the module survives with exactly the same type string. |
| Anonymous class, anonymous module or other kind | The key cannot survive. |

`Supported` states these requirements and `permits_iff` proves that the
executable check implements them. The key observation in `persists` is that
a wrapper supported in a smaller table is supported in a larger one with
the same fixed types. Deleting a key cannot repair a mismatch. Class lookup
reads facts and declarations independently of the shrinking table. This
extends `correct` and `accepted` to the simultaneous loop, including mixed
cycles. The result is greatest by inclusion **for that initial table**.
If a future rule replaces a type during withdrawal, revisit this argument.

[The Writer comparison](../verification/lean/selection_test.rb) records the
Ruby table at obstruction checks, compares successive key sets with Lean
rounds and checks the final set and unchanged type strings. On the original shop
fixture all 67 initial keys survived. A synthetic case using shop facts
goes from 5 to 4 to 3 to 2. An anonymous wrapper blocks Third, Second loses
its wrapper, then First loses a dependency named by a repeated row. Fourth
and Fifth keep each other. A separate case keeps Third while rejecting
Second for a type mismatch.

```sh
bundle exec ruby verification/lean/selection_test.rb
```

For the withdrawal theorem alone, the mapping to method keys, the initial decisions,
class lookup, and the Ruby implementation are trusted or tested. The proof
does not choose between alternative initial signatures, validate diagnostic
messages, or cover the separate guard and rendering passes.

## Third result — from withdrawal to generated RBS

[Emission.lean](../verification/lean/Emission.lean) composes the withdrawal
checker with a check on parsed method definitions. For any accepted input,
`Withdrawal.Emission.verified` gives the greatest surviving set and all three
of these guarantees for the initial candidates.

| Key | Required output in the generated files |
|---|---|
| Already declared directly by the application or a loaded signature | No duplicate definition |
| Survives and has no such declaration | Exactly one definition with the selected overloads in order |
| Removed and has no such declaration | The same definitions as a separate run without shipped contracts |

The [comparison test](../verification/lean/selection_test.rb) reads all RBS
texts returned by the same Writer whose removal rounds it observed. It
parses candidate types in isolated method declarations and parses the actual
files separately with RBS. Keys retain the owner, singleton marker and
method name. Each definition retains an ordered list of method type strings
from the parser, including an explicit marker for an open overload list.
An absent key has no definitions. A second Writer with the same facts,
outlines and declarations supplies the fallback for withdrawn methods.

On the original shop fixture the checker accepted all 67 survivors, including 48
with two overloads each. The mixed chain exercises three withdrawals. A
patch case keeps a selected method out of generated RBS because the
application already declares it. Negative tests edit actual generated
texts before parsing. They remove a method, change its type, move its
owner, change its kind, add an overload, duplicate a declaration and
restore a withdrawn type. Removing a survivor from both the result and
the files also fails because the initial table still requires it.

Run `bundle exec ruby verification/lean/selection_test.rb` from the root.
The comparison checks the Writer's in-memory files before disk I/O.
It trusts the Ruby extraction, parser, canonical type printing, declaration
lookup and fallback run. It does not verify visibility, annotations, aliases,
name resolution, unrelated keys or the checker’s interpretation. The
theorem is conditional on acceptance. A new input can expose a disagreement
with the rendering policy, for example where another generator takes priority.
Investigate such a case before changing the policy.

## Fourth result — which contracts enter the table

[Candidates.lean](../verification/lean/Candidates.lean) starts from the
ordered, expanded rows of contracts and observations about each row.
It checks the rules behind `Contracts.standing`, `Writer#withheld` and
`Writer#held`. The [comparison test](../verification/lean/selection_test.rb)
uses Ruby verdicts as test expectations only.

- A premise requires an active definition and a digest in the reviewed list.
  An unanswered premise fails. Every premise of the contract must pass.
- The app must have no recorded write to the variable read directly or
  through another method, and no recorded call of a listed writer.
- The method must be available with the expected parameter shape. Every
  referenced class or module name must be known.
- The answer must report a definition on the owner. An attribute reader
  must read the expected variable. Other methods require the right gem and
  path, plus the expected def, statement or generator identity.

`eligible_iff` equates the executable decision with these requirements.
`exact_table` proves that every accepted key has a qualifying row and
every qualifying row contributes its key. If rows compete for a key,
the last qualifying row determines its type. Later refusals leave it
intact. This describes Ruby's order dependence and does not settle
whether conflicting contracts ought to be allowed.

`Candidates.verified` connects this table to withdrawal and emission.
When both checks pass, each surviving key without a direct declaration
has one generated definition with the parsed overloads of an authorized
row. The earlier theorem still checks declared and withdrawn keys.
Run `bundle exec ruby verification/lean/selection_test.rb` to exercise all
three stages. On the original shop, 67 of 69 rows entered the table. The two methods
on ActionMailbox::Base, `inbound_email` and `mail`, were unloaded.
Additional cases exercise changed bodies, writes, missing answers, reader
identity, generated definitions, repeated keys and an empty result.
The checker rejects added or missing keys and a changed selected type.

The proof starts after expansion and lookup. Ruby still supplies the
matched body and first method answer, availability of the method (including
model-generated methods), parameter rendering, name extraction and lookup,
and recorded writes. The bridge also constructs the dependency graph and
maps observations to keys. These inputs and the accuracy of reflection
remain assumptions. The theorem does not establish that a contract itself
describes all runtime behavior.

## Coverage

[Measure both denominators](metrics.md#verified-rbs-generation-coverage)
with `bundle exec ruby verification/metrics/verified_rbs.rb`. The
[comparison bridge](../verification/lean/selection.rb) returns a report
only after the Lean checks pass. Inspect the uncovered keys before choosing
the next proof. The shop baseline leaves 88 registry keys and 3 additional
record-interface keys outside direct emission.

## Registry results

[RegistryResults.verified_on](../verification/lean/RegistryResults.lean)
preserves the greatest surviving set and links each checked, undeclared
survivor to an authorized row. There must be exactly one emitted definition
with at least one overload. Every overload must have the same parsed result
as the row. The Ruby bridge supplies the scope, canonical RBS method types
and their return projections. An open overload tail has no projection and
fails the check. This compares syntax after parsing, without proving that
the contract describes runtime behavior.

The report lists these keys under `registry_results`. This check alone
cannot detect a missing overload if another remains with the right result.

## Complete attribute signatures

[RegistryShape.verified](../verification/lean/RegistryArguments.lean)
combines that result with exact nested-list equality for four instance
methods. [The model](../verification/lean/RegistryShape.lean) takes ordered
columns, virtual attributes and aliases from Ruby. It keeps aliases pointing
to existing attributes unless the alias shadows an existing name. It forms
the union of literal symbols and String, with bot for an empty symbol list.
Both `increment` and `decrement` take an optional positional `by`.
[The toggle rules](../verification/lean/RegistryToggle.lean) omit it and
distinguish the model result from the nullable boolean of `toggle!`.

`checkAll_iff` characterizes acceptance for every supplied entry. Each must
survive, be undeclared, belong to the result check, and have exactly the
specified definitions and overloads. Each rule here expects one definition
and one overload. The bridge supplies
rule association, model facts, scope and RBS parsing. Quoted symbol names
and nonstandard owner names stay outside this check.

`registry_shapes` is the part of `registry_results` that counts as verified.
Remaining Registry keys stay in `registry`. Run
`bundle exec ruby verification/lean/registry_shape_test.rb` to see a
same-result argument mutation rejected.

## Column and assignment signatures

[Column rules](../verification/lean/RegistryColumn.lean) use database columns
and non-shadowing aliases of columns. Virtual attributes cannot enter this
domain. The bridge supplies the Rails version decision for the optional
`touch:` keyword of `update_column`. Both counter bang methods take it.

[Assignment arms](../verification/lean/RegistryAssignments.lean) use ordered
model attributes and aliases, then fill missing names from associations and
public setters. Ruby supplies canonical write types, association types and
setter names. Lean assembles the ordered list independently of the Writer's
templates. For `update`, `update!` and `assign_attributes`, it expects keyword,
braced record and String-keyed hash arms, omitting only the braced record
when there are no fields. `assignment_complete` connects the accepted output
to the expected count and every indexed arm. The experimental permitted
parameters path and unsupported names remain outside this check.

## Record interface correspondence

A contract may name `Order#save` while the generated declaration lives at
`Order::_Record#save`. A matching name alone cannot establish that the
class includes that interface. The bridge reads the class includes,
interface declarations and physical method definitions from the very
same generated RBS that supplies the coverage denominator.

[RecordEmission.correspondence](../verification/lean/RecordEmission.lean)
checks each routed surviving instance key. Its class must directly include
its own absolute, argument-free `_Record` exactly once. There must be one
non-generic interface declaration, one physical definition with the same
method name, no competing direct definition and exactly the overloads
passed to the logical contract check. The bridge supplies the parsed
layout, model identity, route scope and key encoding.

`RecordEmission.verified` composes that link with candidate selection,
greatest-set withdrawal and the ordinary or Registry output theorem.
A route alone earns no coverage. The report keeps `key` logical and
`emitted_key` physical. Neither projection adds a generated definition.
This is a structural check on the generated declarations. It does not
prove general RBS lookup through ancestors, alias resolution, Ruby dispatch
or the decision about which methods a module needs on its self type.

## Column-value overloads on both paths

[RegistryColumnValues](../verification/lean/RegistryColumnValues.lean)
uses stored columns and aliases of stored columns. Virtual attributes and
association writers do not contribute. Ruby supplies canonical write types
and whether this Rails version accepts the touch option. Lean replaces an
existing touch field in place or appends it when enabled, then constructs
the exact ordered keyword, optional record and String-keyed hash arms.
All must return bool.

`RegistryShape.verified` covers direct output. For `_Record`,
`RecordEmission.verified` checks the same rule against the physical
definition. Its corollary `routed_column_values` gives the physical arm
list and its length. The Shop regression narrows just the first touch
keyword. The result and routing checks still pass, but the shape check
rejects the output.

## Next experiment

Follow the [verification plan](../verification/PLAN.md#verified-rbs-generation).
Measure gaps on other applications and connect inference evidence to
the emitted definitions. Complete contract coverage on one fixture says
nothing about unverified methods outside that denominator.

## Take a verification task

Each issue in [the verification queue](https://github.com/meganemura/sigfactory/issues?q=is%3Aissue+is%3Aopen+label%3A%22queue%3A+verified-rbs%22)
includes the base, allowed edits, statement or behavior, examples and checks.
Use Ruby 4.1 and an authenticated GitHub CLI with issue comment access.
Read [AGENTS.md](../AGENTS.md) and the issue. No separate coordination
service is needed. Use a unique name and keep it for the whole assignment.

```sh
export GITHUB_REPOSITORY=meganemura/sigfactory
name="verify-$(ruby -rsecurerandom -e 'puts SecureRandom.hex(8)')"
bin/queue verified-rbs next --claim --as "$name"
```

Exit 3 means no free work. To choose a specific free issue instead, use
`bin/queue verified-rbs claim NUMBER --as "$name"`. Only work after a
successful claim. Use a separate branch and check for an existing PR.
Read the issue's pinned dependencies before choosing the branch base.
Keep the theorem statement, assumptions, shared checker and counters fixed.
If a counterexample invalidates the specification, post it on the issue
and release the task instead of weakening the statement.

Open a PR with `Closes #NUMBER` and the observed test results. Replace
NUMBER and PR with the two actual numbers. A PR keeps its issue held until
merge. If stopping without a PR, release the claim with a short reason.

```sh
bin/queue verified-rbs done NUMBER --as "$name" --pr PR
# Or, when stopping without a PR:
bin/queue verified-rbs release NUMBER --as "$name" --note "Reason and next step"
```

### Settled inference experiment

The first [verified inferred method](research/plan-6-inference.md#first-verified-inference-method)
is CodeTriage's GitBranchnameGenerator#initialize. This conditional result
uses a switch-on run, an independent source scan, a final round comparison
and the actual generated RBS tree. The public Shop coverage calculation
remains separate.

The [case-return replay](research/plan-6-inference.md#one-theorem-for-two-more-methods)
adds Repo#color and Repo#weight with a single Lean theorem. The same
generated CodeTriage tree now has three verified inference keys.

The [string-expression replay](research/plan-6-inference.md#string-expressions-and-assignment)
raised that count to nine, with unchanged trace and generated RBS digests.

The [native join experiment](research/plan-6-inference.md#native-join-calls)
adds one conditional method, bringing the research count to ten. The
proof assumes the native normal-return contract and checks dispatch
against a Rails execution.

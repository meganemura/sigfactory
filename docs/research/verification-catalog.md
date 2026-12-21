# Generate, Verify and Change

**Generate** aims to give an existing Rails application useful types without handwritten RBS or a collection. It owns implementation, diagnosis of untyped results, application measurements and rollout. **Verify** defines the Ruby semantics, proves rules, checks that the implementation and actual RBS agree, and records the remaining assumptions. **Change** uses those semantics to explain which observable behavior is preserved, where it changes and what remains unknown.

[Review behavior, not code.](behavioral-review.md) Let machines prove what stays the same. Let humans decide what should change.

## Working agreement

Generate can ship experimental rules before proof. Verify can explore difficult semantics before an implementation exists. Keep separate records of an open question, a proved statement, an implemented rule, a checked connection to generated output and a measured change. Only mark a method verified when its full obligations and revision-matched evidence pass. An application returning a value of the same type after an edit can still change behavior.

Start from a measured gap or a disputed premise. Exchange the smallest positive case, a counterexample, the source and output keys, flags and revisions. Verify returns the applicability test and invalidation conditions. Generate returns the implementation, paired outputs and losses. Verify replays the actual output, reports mismatches and updates this catalog. Revisit evidence at each rule choice, proof, implementation, premise change or new counterexample. Keep research on Ruby evaluation, findings and observable changes moving independently. A future merge policy needs explicit preservation obligations and treatment of unknowns.

## Shared measures

- **Type Coverage** counts distinct application methods in checked files with a non-untyped return over all defined methods there. Typed parameters and fields are separate slot measures.
- **Call Coverage** sums typed calls and divides by all calls including errors. Report unread files and incomplete checks. Record the checker and scope. Compare site transitions as well as totals.
- **Verified Coverage** counts verified methods over all generated methods including skeletons. Also show verified contract-derived methods over surviving contract-derived methods separately. Individual reads, rule applications and partial proofs have their own counts.
- **False Findings** count distinct reported findings refuted by review. Show reviewed scope, pending cases and evidence. A checker error alone establishes neither a defect nor a false finding.
- **Trusted Assumptions** list what is taken on trust, how it could fail, and which witnesses can discharge it. Record premise reductions even without coverage gains.

Use [Stats](../../lib/sigfactory/stats.rb) and [metrics](../metrics.md). Missing, stale, incomplete or empty evidence must be distinguished from measured zero. Never pool plain-source runs with booted Rails measurements. See the [paired experiments and wider inventory](inference-transfer.md).

## First transfers

### Direct primitive send and positional arity

**Decision.** Keep a computed selector as a potential caller unless every effective route is covered. For ordinary Ruby methods, an immediate primitive send removes one selector. For a known list of remaining positional values with no keywords, count required leading and trailing slots together. Fewer values cannot enter the selected method. Optional and rest slots cannot cover a missing required slot.

**Use.** For `send(name)` and `def keep(x)`, exclude this direct edge only. `send(name, 1)` must retain it. Check the receiver set, the effective dispatcher and target definitions, selector removal, argument form and the parameter shape. A trusted baseline for the primitive on each receiver is needed. A spelling or source location is insufficient. Ordinary visibility failure can prevent entry. Retain any alternative route through missing-method handlers, proxies or argument adapters.

**Refuse or invalidate.** A wrapper `def send(name); super(name, "added"); end` can enter the one-argument target. Invalidate on changes to ancestry, aliases, refinements, singleton methods, runtime replacement, target parameters or the reachable receiver set. Keep splats, forwarding, keyword packs, delayed method objects, empty evidence and unknown routes. Active Support try and try! require independent contracts.

**Evidence.** [PrimitiveSend.directTooFew and sound](../../verification/lean/PrimitiveSend.lean) reuse Positionals and NewBinding. The modeled admission test assumes all real entries are represented and the target binds the delivered arguments. Run `bundle exec ruby verification/lean/primitive_send_test.rb`. Ruby 3.4.10, Parameters.names_in, passed, accepts? and Lean agreed on 360 direct cases, plus six conservative checks. The experimental SIGFACTORY_SEND_ARITY implementation consumes syntax counts. The explicit-definition guard in 4e3195c4 addresses one counterexample. Full dispatch extraction, downstream parameter types and emitted RBS remain open. Potential gain is fewer spurious dynamic callers. No verified-method gain claimed.

### Direct constructor binding

**Decision.** For a standard construction route, check positional bounds, required and permitted keywords, keyword rest and conversion to a positional hash. `C.new` cannot bind `initialize(x)` through ordinary forwarding. `C.new(a: 1)` can supply a hash when the target has no keyword parameters.

**Boundary.** Trust the normalized call and actual path from new to initialize. A custom new that supplies an argument, a changed forwarding chain or unknown spread invalidates exclusion. [NewBinding.exact_shape and sound](../../verification/lean/NewBinding.lean) are compared with Parameters.takes? in new_binding_test.rb. SIGFACTORY_NEW_SHAPE is experimental. [Plan 6](plan-6-inference.md) reports slot opportunities. Recheck every newly admitted parameter against its generated signature before promotion.

### Memoized constructors and truthy fallback

**Decision.** For `@item ||= Item.new(id: 1)`, keep truthy old values and include every normally returned fallback arm. Absence, nil and false trigger evaluation. Zero and the empty string do not. If a previous write stored an integer, a string fallback alone cannot justify a String result. A nil reset is compatible with a standard constructor that returns an Item on normal completion.

**Boundary.** Require complete writes, stable ordinary constructor lookup, faithful assignment traces and no unmodeled return or reentry. Invalidate on changes to writers, field aliasing, defaults, dispatch or a mismatched RBS key. A prelude may run even on a cache hit. Changing ||= to || can change the next read. [MemoConstructor.emitted](../../verification/experiments/method_ast/MemoConstructor.lean), [MemoOptional.normal](../../verification/experiments/method_ast/MemoOptional.lean) and MemoWrites.exact connect to opt-in SIGFACTORY_IVAR_MEMO. Six of seven plain-source gains have conditional checks. Keep the extra error classification open. See [the exact experiments](inference-transfer.md#paired-text-only-generation-on-four-application-trees).

### Contract withdrawal and emission

**Decision.** Select eligible rows, withdraw a candidate when a prerequisite fails and cascade through dependents. Preserve the greatest admissible subset of this candidate table. An unchanged independent entry survives. A selected entry with a missing dependency cannot remain. Compare every parsed overload and its emission route, including record interfaces and the contract-free fallback.

**Boundary.** [Candidates.verified_on](../../verification/lean/Candidates.lean) and [RecordEmission.verified](../../verification/lean/RecordEmission.lean) depend on extracted candidates, contracts, lookup and layout facts. Invalidate on changes to those facts, suppression, dependency graph, output or revision. Contracts, Registry and Signatures are implemented. Run verification/metrics/verified_rbs.rb with matching generated evidence. This can protect verified coverage even when type coverage decreases. A contract's truth in the running application requires separate evidence.

### Effective dispatch and invalidation

[SendLookup.precise, retained and invalidate](../../verification/lean/SendLookup.lean)
connect direct-send pruning to PartialLookup. Associate each possible
receiver with an ordered snapshot of misses, definition identities,
blocked slots and unknowns. A reviewed primitive wins exactly when it
wins in every completion of that snapshot. An unknown before the winner
prevents exclusion. An unknown after it cannot change the first lookup.
One changed winner in a represented alternative restores the potential
caller. Refresh the snapshot before rechecking. Old evidence cannot
establish its own freshness.

Run `bundle exec ruby verification/lean/send_lookup_test.rb`. The Ruby
replay compares bound public methods on the same receiver to a clean
baseline before and after prepend, singleton overrides and undef.
Its collapsed observation describes only the current winner. The
partial-chain examples are synthetic. Assume complete receiver coverage,
ordinary reflection, stable method tables, a trusted baseline, selector
and argument preservation by the pinned primitive, and independent
treatment of indirect forwarding routes. This is an invalidation rule
for inference evidence. It does not establish behavior preservation of
arbitrary edits or a production coverage delta.

### Prefix before a memoized read

[MemoPrefix.normal and preserved](../../verification/experiments/method_ast/MemoPrefix.lean)
cover two distinct questions for `x = prepare; @v ||= C.new(x)`.

* **Inference.** Check the field invariant **after** preparation, including
  block and callback effects. Require normal builds to return a C and
  the emitted type to name C. An exception supplies no normal result.
  Reject nonlocal returns, e.g. a block returning nil from the method.
  The prefix may log events without changing the inferred return type.
* **Change.** Moving preparation into the fallback skips it on a hit.
  Pure, total preparation preserving the field suffices. On a miss,
  preparation that fills the field can suppress the original build.
  Recheck both paths whenever preparation, dispatch or observation changes.
  The exact test compares result identity, final field and ordered events.
  Record exception identity and other visible effects in events if relevant.
  Assume the same transitions where both programs execute the same steps,
  with no interleaving or divergence.
* **Transfer.** Model and synthetic Ruby tests only. The engine emitted a
  gained signature with a block-bearing prefix in the paired sample.
  Its post-prefix invariant and control effects remain open. No additional
  connected signature or coverage increment.

### Inline iterator before a memoized read

[MemoBlock.exact](../../verification/experiments/method_ast/MemoBlock.lean)
characterizes normal return typing per finite trace. For a synchronous
inline block, continue on ordinary completion or next, resume after the
iterator on break, and check a method return immediately. On entry to
the memo expression, accept nil, false or an instance of the output class.
A foreign truthy write followed by reset is safe for this read. A break
between the write and reset exposes the foreign value. Even a cache hit
cannot protect against an earlier block returning nil from the method.

Require all possible traces, including indirect writes, and a constructor
whose normal result has the promised class for every reachable input.
Encode cleanup effects and actual control targets before applying the
rule. Reject unknown dispatch, escaping closures or incomplete traces.
This projection omits the selected collection and effects irrelevant to
this return. It cannot certify equivalence of edits or future reads.
Research only, no new RBS matches.

### Effects of calls before a memoized read

[MemoEffects.normal and exact](../../verification/experiments/method_ast/MemoEffects.lean)
compose summaries of normal exits relative to one caller field. Start
with a falsey field or an instance of the promised class, or mark the
input unknown. Keep the flag for a frame-preserving call, replace it
for a known write and clear it for unknown effects. Compose in execution
order, intersect alternatives and include zero trips for loops. A mandatory
nil reset after an unknown call restores the guarantee. A reset inside
a possibly empty loop alone cannot.

Require summaries covering aliases, callbacks, all dispatch candidates
and cleanup. Recompute on changes to those dependencies. Check bypassing
returns separately with MemoBlock and require a typed normal build.
Exactness holds for independent nondeterministic effects in the model.
A rejected summary can describe infeasible paths in Ruby. No production
extractor or coverage credit yet.

### Caller-visible object identity

[MemoIdentity](../../verification/experiments/method_ast/MemoIdentity.lean)
projects aligned record reads onto pairs of references a caller can
compare. `typed` consumes an accepted effect summary per execution.
`reset` exhibits an edit preserving that type while changing identity.
`reports` characterizes every pair emitted by the diff and `exact`
characterizes an empty diff. Compare references within each run. Fresh
allocations in separate runs need no common numbering.

Require distinct aligned labels, live references, faithful record IDs
and standard identity comparison. Include pre-existing aliases among
the reads. Reject missing observations or changed control flow before
alignment. Recheck when these premises or the cache policy change.
An empty result covers only those identity comparisons. Contents,
exception paths, side effects and other callers need separate proofs.
Synthetic experiment only. No change to verified method counts.

### Retained references and writes

[MemoMutation](../../verification/experiments/method_ast/MemoMutation.lean)
connects identity differences to a caller reading one mutable field.
`lookup` proves that the most recent write through an alias wins.
`probe` shows when one write exposes an identity difference.
`contexts` characterizes agreement for every finite sequence of aligned
constant writes through a specified set of retained references. It holds
exactly when each reference has the same alias relationship to the read
target in both runs.

Require aligned live records, equal initial target contents, ordinary
successful field writes of natural numbers and no other intervening
effects. Recheck dispatch, mutability, reference lifetimes and statement
order on edits. A custom setter, an observed intermediate value or a
write depending on an earlier read needs a richer model. A possible
distinguishing caller does not establish an actual application change.

### Intermediate reads in caller order

[MemoObservations.exact](../../verification/experiments/method_ast/MemoObservations.lean)
proves that scanning prior writes per load yields exactly the ordered
list of differing reads from executing two heaps. Each row contains
the load label and both values. Repeated labels retain multiplicity.
The heaps may start with different contents. Require an aligned finite
event stream, ordinary successful field access, live references and
the same constant writes on both sides. Revalidate alignment if a read
feeds control flow or a subsequent write. An empty report covers only
the listed reads. It says nothing about unobserved final heap contents.

### First divergent caller decision

[MemoBranches.aligned and earliest](../../verification/experiments/method_ast/MemoBranches.lean)
check a common finite caller tree with paired references, ordinary
constant field writes and pure predicates over natural-valued fields.
No split means both independent executions have identical decision
traces. A split gives the site and both outcomes after a common decision
prefix. Do not align subsequent events by position. A changed decision
may still lead to equal outputs. Conversely, equal decisions can conceal
different values. Keep intermediate reads as a separate observation.

Require actual dispatch implementing each predicate, ordinary field
access and aligned caller syntax. Invalidate on changed control targets,
side effects in guards, exceptions or unmodeled writes. The current
fixtures do not establish these premises for arbitrary Ruby callers.

### Rejoining after different decisions

[MemoRejoin.rejoin and checked](../../verification/experiments/method_ast/MemoRejoin.lean)
execute each arm independently to a common exit. Compare the field
values of retained references and the alias relationship of every
retained pair. Agreement is necessary and sufficient for equal read
results in **all** shared finite continuations consisting of ordinary
loads and constant stores on those references. A mismatch has a
witness of at most two events, a read or a write followed by a read.

Require a complete set of live references, a single mutable natural
field, unrestricted successful writes, pure guards and a genuine join.
Recheck on escape, freezing, custom accessors or extra effects. Each
arm's own visible behavior needs separate verification. A rejected
universal check may still admit a specific continuation.

### Bounding direct public_send names

[SelectorBound.excluded](../../verification/lean/SelectorBound.lean)
decides exclusion per name in a model of independent name bounds and
lookup completions. Represent **every** path to dispatch. Add an unrestricted
entry for any unaccounted caller, including external invocation of a
public method. No rows means no pruning. On each path intersect the
entry bound with the surviving guard bound, then union across paths.
An unrestricted side contributes no restriction. Require the effective
primitive on every possible completing lookup. An unknown wrapper may
retarget arbitrarily. Invalidate the corresponding exclusion on any
new path, changed pin or stale name bound.

For example, a final identity check against the symbols alpha and beta
can bound even a public parameter if the tests are standard and dominate
the call. Two observed callers passing those literals cannot. Bounds
describe the actual selector **after** argument evaluation. Drop stale
bounds on reassignment, alias mutation, conversion or uncertain encoding.
Preserve separate edges for method_missing, reflection, eval and all
other indirect effects. The theorem addresses direct selector names only.
It does not show that a target exists or that dynamic replacement is absent.

Run `bundle exec ruby verification/lean/selector_bound_test.rb`. The
checker is ready for synthetic integration with explicit evidence.
Production extraction, effect closure and measured gains remain open.

### Correlating a selector with its arguments

[SelectorBinding.sound, one and invalidated](../../verification/lean/SelectorBinding.lean)
retain a direct entry if the same represented path admits its name and
its binding shape. For pinned primitive dispatch with an unrestricted
name and one plain argument, the exact test is binding one positional
and no keywords. A single optional positional works. A keyword-only
method or two mandatory positionals do not. An empty path set or a
possible wrapper keeps the candidate. Spread and forwarding supply no
arity restriction. Invalidate on selector, argument, lookup or target
definition changes. Require faithful ordinary parameter extraction.

This rule only addresses **entry to a direct method body**. A failed
binding can still raise. Argument evaluation, method_missing forwarding,
reflective calls, aliases and method replacement require their own edges.
Do not use the rule alone to release a dynamic replacement refusal.

### Re-splatting a missing call

[MissingBinding](../../verification/lean/MissingBinding.lean) starts
after an ordinary method_missing handler consumes the name. For a
verified drop of leading arguments and append of plain values, compute
the new count and inspect the **new** final value. A keyword-flagged
Hash can turn into keywords on a splat. For unknown tail evidence keep
the positional possibility and any keyword list on one fewer argument,
including an empty list. Testing just required keys suffices alongside
the positional possibility in this binding model. The theorem is exact
for the abstract alternatives. Ruby-to-model transfer remains conditional.

Only use with a known final array splat, ordinary dispatch, faithful
parameter extraction and represented symbol keys. Invalidate on handler
or target changes, uncertain array edits, conversions, explicit keywords
or other forwarding forms. Retain arbitrary routes in those cases.
Never infer that a rejected target makes the handler itself unreachable.

### Rechecking an excluded missing-call route

[MissingRecheck](../../verification/lean/MissingRecheck.lean) checks
three lookup chains on each represented path. The original selector
must still miss, the handler and forwarded target must still resolve
to the definitions supporting the transform and binding evidence, and
the current forwarded shape must still fail to bind. A new direct body
can bypass both pins. An unknown slot before a winner invalidates the
lookup evidence. A hole after an effective winner or undef barrier need
not. An empty path inventory never authorizes reuse.

Recompute current routes, argument counts and tail evidence. With the
same count and pinned definitions, a rejection covering an unknown
tail also covers any refinement of that tail. This reuses a binding
fact only. Require complete fresh snapshots, matching receiver and
selector identities, pinned send semantics, faithful handler summaries
and independent treatment of other effects. Changed or uncovered paths
require reanalysis. No runtime monitor or production coverage credit.

### Scoped forwarding with three dots

[ForwardingSite.exact](../../verification/lean/ForwardingSite.lean)
checks ordinary target entry at an inner public_send with a separate
selector and a hidden forwarded argument packet. Count arguments after
the missing name once. For an empty keyword list, keep both positional
and possible last-hash conversion routes. Otherwise require the actual
keyword split. This is exact for those modeled alternatives.

[Prism extraction](../../verification/lean/forwarding_site.rb) recognizes
a local scoping block and the bare model receiver call. It does not
identify a runtime class or guarantee that a selector local still holds
its initial value. Supply the incoming count and keys separately.
Require a reached site, effective forwarding semantics, normal target
parameters and faithful packet evidence. Recheck guards, scoping,
delegation cache, dynamic definitions, alternate super paths, selector
writes and receiver changes separately. Do not close a call graph from
this syntax match.

### Generated relation delegation

[GeneratedDelegation.exact and sound](../../verification/lean/GeneratedDelegation.lean)
check three phases separately. At the initial miss, require evidence
for absence, the handler and the model's public_send. For a generated
named call require the direct template. For a generated reflective call
also require the model's public_send. Require the effective model target
in every phase. Capture the miss before generation, even when the
handler installs a method before forwarding. Retain a candidate if
any represented phase fails validation or the inventory is empty.

Assume complete fresh phase coverage, faithful method identities, the
same selector and packet, normal scoping, a public target, and the packet
contract on each validated route. Invalidate on template, target,
lookup or scope changes. This protects a binding exclusion. It does
not establish equal side effects, cache state or results.

### Checking generated delegation templates

[DelegationTemplate.sound](../../verification/lean/DelegationTemplate.lean)
combines the phase lookup obligations with symbolic name, positional,
keyword and block transfer. The [source check](../../verification/lean/delegation_template_test.rb)
pins the reviewed file by digest, inspects the two interpolation sites
in the named template and reads local names and lexical depths from
the reflective template. Any source drift requires fresh review.
For a changed template do not update the digest without checking the
enclosing control flow and bindings again.

This is pre-binding transfer. Trust Prism extraction, valid selector
interpolation, runtime capture of the expected variables, code generation
and installation, normal scoping and Ruby forwarding semantics. The
file check exercises template validation only. Runtime lookup evidence
remains a separate input to the composed theorem.

### Provenance of cached named delegates

[DelegationCache.history, provenance and sound](../../verification/lean/DelegationCache.lean)
cover completed, serialized, single-name batches with no alias. An
existing owner definition bypasses generation. Otherwise the initial
cache wins, then the earliest completed installation for the namespace
and canonical selector, then the current template. The identity of
the selected body must match the reviewed named delegate and current
lookup evidence. Changing owners alone does not clear a namespace.

Require a complete initial cache and request history or an independent
observation of the selected body. Never interpret unknown history as
empty. Require stable keys, ordinary method lookup, successful generation
and no external mutation, reentry or concurrent installation. Evidence
for guards, target dispatch and binding remains separate.

### Observing an installed named delegate

[DelegationObservation](../../verification/lean/DelegationObservation.lean)
allows an independent check of the effective named method and its
target. Every cache history consistent with that installation supports
the same positive reuse decision. The direct proof of symbolic forwarding
does not require reconstructing any history. A changed winner at either
lookup invalidates it.

The CRuby fixture retains a reviewed literal def's instruction sequence
in memory and uses ordinary public lookup on controlled receivers.
Trust stable model access, scoping, lexical context, visibility,
selector, reflection and no intervening mutation. Never persist object
IDs as evidence. Matching file and line are insufficient. Even identical
instruction sequences do not establish equal captured values for
define_method blocks. Reject those and unreviewed bodies. Same-source
recompilation can cause conservative rejection.

### Capturing a named delegate at compilation

[DelegationBootstrap.exact and sound](../../verification/lean/DelegationBootstrap.lean)
require one reviewed compilation event and the same child instruction
sequence installed as the effective public method. Under the compiler
premise this supplies the body identity used by the observation theorem.
A cache hit alone cannot establish the initial reference. A retained
reference from an earlier reviewed compilation may still match.

The [CRuby fixture](../../verification/lean/delegation_bootstrap_test.rb)
observes one thread within a controlled batch. Trust the compiler,
event completeness, source comparison, ordinary reflection, a stable
lexical context and serialized installation. Only a single literal
definition is admitted. Recheck the effective target, model and scoping
at use. Unknown preexisting processes, missing events, closures or
multiple compilations need independent evidence.

### Separate definition and lookup effects

[DispatchEffects.sound](../../verification/lean/DispatchEffects.lean)
checks a finite set of names for **one effect at a time**. Cover every
effective dispatch path with a pinned primitive and an entry or guard
bound. Every allowed name needs at least one row. Every row for that
name must exclude the effect locally and call only names in the set.
Induction on a finite path to a hazard handles recursive calls without
assuming termination. Missing summaries and unresolved paths fail closed.

Require a complete conservative call graph, including reentry, callbacks,
aliases, dynamic code, forwarding and method_missing. A familiar name
does not imply purity. Use distinct summaries for definition writes
and changes to lookup order. This proves absence within supplied rows.
It does not validate extraction or authorize changing production defaults.

### Localizing changes to modules contributing lookup entries

[MixinFootprint.safe and exposed](../../verification/lean/MixinFootprint.lean)
reuse the effect graph with owner identities as nodes. Start at a
prepended module and follow every module whose methods it can contribute.
For a queried method, check absence of local hazards including undef
and closure under all such edges. Additional rows on owners outside
this region cannot introduce a reachable hazard. At every reachable
owner a hypothetical local hazard has a path to the root. That path
does not prove a particular lookup winner.

Require all affected owners including those written by callbacks.
Invalidate on unknown receivers, alias uncertainty, new edges crossing
the boundary, missing module summaries or changes to the host chain.
A module including the protected root need not itself contribute to
the root. Check the direction of the edge. Keep unrelated definition
writes and host dispatch obligations separate.

### Constant aliases after module installation

[MixinAlias](../../verification/lean/MixinAlias.lean) fixes the region
by installed object identities. A copy snapshots the source binding.
Rebinding the original slot leaves that copy intact. Resolve each
hazardous write against its environment at that event. Reject unknown
write targets. A temporary unknown slot overwritten before any use
need not invalidate the check.

With a closed hazard-free region, separation suffices. If all region
members are reachable and all writes are resolved, separation is also
necessary for absence of abstract hazards. A hazard can still be masked
by method lookup. Trust lexical slot resolution, stable object tokens,
event ordering and completeness of callback effects. Recompute the
region on new installation, autoload effects or host-chain mutation.

### Lowering constant operations into alias events

[MixinAst.preserves and sound](../../verification/lean/MixinAst.lean)
connect a successful straight-line run to the exact sequence of owners
written for one selector. Given a closed dispatch region containing the
root, acceptance excludes a modeled hazard reachable from that root.
Check the whole run even for writes to other selectors.

* Accept a write to a fresh replacement outside the installed region.
  Invalidate on a matching write through a saved alias of the installed
  module, even if its old constant has been removed.
* [Prism reader](../../verification/lean/mixin_ast.rb) supports simple
  constant copies, Module.new, remove_const and literal symbol method
  definitions returning a symbol. Refuse unknown bindings, shadowing of
  Module, conditional execution and unsupported statements.
* Trust extraction, one ordinary scope without fallback or autoload,
  accurate initial identities, unique fresh tokens per execution,
  standard operations without hooks or exceptions, and complete edges
  and writes. Recompute on changes to any of these inputs.
* Research replay only. No gem integration, emitted RBS link or measured
  coverage gain. Establish the region and execution boundary before use.

### Branch-dependent module aliases

[MixinBranch.allSafe](../../verification/lean/MixinBranch.lean) checks
both outcomes of one local-variable test. Replay the common suffix
with each branch's own bindings. If either arm saves the installed
module, a later matching definition through that alias blocks reuse.
Replacing the alias with a fresh module on **both** paths before the
write can restore eligibility. A missing binding on either path fails
even for a different selector.

The [reader](../../verification/lean/mixin_branch.rb) assumes a known
local in scope and the same premises as the straight-line reader.
A predicate call could mutate dispatch and is unsupported. The theorem
quantifies over both outcomes regardless of feasibility. Recheck both
paths after any edit. Research only, no generated RBS or coverage claim.

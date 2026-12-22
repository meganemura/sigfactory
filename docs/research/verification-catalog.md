# Generate, Verify and Change

**Generate** aims to give an existing Rails application useful types without handwritten RBS or a collection. It owns implementation, diagnosis of untyped results, application measurements and rollout. **Verify** defines the Ruby semantics, proves rules, checks that the implementation and actual RBS agree, and records the remaining assumptions. **Change** uses those semantics to explain which observable behavior is preserved, where it changes and what remains unknown.

[Review behavior, not code.](behavioral-review.md) Let machines prove what stays the same. Let humans decide what should change.

## Verify research program

Generate owns inference and dispatch implementation, Rails and library
contracts, application coverage and Pages. Verify owns Ruby semantics,
proof infrastructure, verification tools and measurements, including
the Change research line. Both use the [transfer protocol](inference-transfer.md#how-to-promote-a-rule).
Review requests, measured blockers and counterexamples before choosing
the next experiment. Prioritize corrections to existing claims. Prefer
reusable semantics and discharged assumptions over raw proof counts.

* Start with [Core Ruby](../../verification/semantics/README.md) and
  [the plan](../../verification/PLAN.md). The translator accounts for
  unsupported syntax conservatively. Its coverage is not a proof of
  faithful translation. CoreRubyPrecision.receiver_reach_sound preserves
  an ivar invariant for a write given the exact-class reach premise.
  Establish that premise separately for extracted programs.
* Reuse [the ledger](../../lib/sigfactory/ledger.rb) and
  [LedgerCheck](../../verification/lean/LedgerCheck.lean) for withdrawal.
  A checked graph cannot establish that extraction found every dependency.
  Recheck against observed reads and mutations before narrowing edges.
* For each rule record the Lean statement, Ruby comparison, AST boundary,
  implementation, output replay, application scope and runtime evidence
  separately. State why each new assumption is needed, where it matters,
  and how to test or discharge it. Track requested, proved, implemented,
  connected and measured independently.
* For [findings](verified-findings.md) separate a possible path, necessary
  failure under premises, and evidence those premises hold. For
  [behavioral review](behavioral-review.md) partition by observable and
  input condition. Equal types can hide different values or effects.
  A change in behavior needs human intent. Missing evidence stays visible.
  Future automated acceptance would require complete impact and observation
  coverage, revision-bound certificates, dependency rechecks and rejection
  of unresolved obligations. Existing review requirements remain in force.
* Report rule, method, call, read and change counts separately. For reuse
  measure reused proofs over affected proofs and elapsed incremental versus
  full checks on matching inputs. Report unavailable measurements explicitly.
  Keep a dated journal of hypotheses, failed checks and next work.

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

### Private caller argument positions

[ParameterPositions.greedy and match_exact](../../verification/lean/ParameterPositions.lean)
refine Positionals.bounds. Arity acceptance only shows some distribution
exists. Reserve the trailing required values first. Fill as many optionals
as possible before giving extras to rest. For every such split the offsets
in Parameters.match select exactly the leading, supplied optional and
trailing values. An omitted optional has no caller value.

* For f(a = nil, *xs, z), f(1) binds z alone. f(1, 2, 3) binds a to 1
  and z to 3. Assigning the first argument unconditionally to a is unsound.
* Require ordinary distinct named slots, valid Ruby parameter order and
  positional values after expansion. Exclude forwarding, spreads, keyword
  conversion, destructuring and default evaluation from this bridge.
* The positional rule is implemented in lib/sigfactory/parameters.rb.
  The [replay](../../verification/lean/parameter_positions_test.rb) compares
  that implementation with Ruby and Lean on bounded inputs. It trusts
  parameter extraction and argument order. It does not verify emitted RBS.
* Recompute on any changed call, signature or dispatch edge. Private
  visibility alone cannot close the caller set. A reflective send or a
  callback can supply a different type. Require exhaustive caller evidence
  and sound argument types before certifying a union. No measured gain.

### Reusing caller unions after adding calls

[CallerUnion.reuse](../../verification/lean/CallerUnion.lean) characterizes
reuse of an exact set of atomic tags under additions. Every new call must
supply a nonempty set contained in the old output. Each output tag must
also have a witness. Recompute after deletion, retargeting or a change
to earlier evidence. The check concerns tag identity, without subtyping.

* With x already typed String or nil, explicitly supplying nil preserves
  the set. Supplying Integer requires widening. Omitting x, spreading
  arguments or passing untyped invalidates the certificate. Omission
  may execute a default and needs a separate evaluation proof.
* Use ParameterPositions.match_exact on valid positional splits.
  CallerUnion.value_covered carries a value from the reference slot to
  the output under sound input tags and inclusion of that call's evidence.
  Establish both for every possible dispatch before claiming coverage.
* Parameters.types already implements this policy for the tested subset.
  The [replay](../../verification/lean/caller_union_test.rb) parses its
  output type with RBS for String, Integer and nil. It does not check the
  final RBS file, normalization of arbitrary types or closed-world discovery.
  No change to coverage.

### Omission and nil in generated RBS

[CallerOutput.exactInputs](../../verification/lean/CallerOutput.lean)
connects one emitted positional slot to the exact caller union. A missing
argument is allowed exactly when the source parameter is optional. A
supplied nil needs a nil tag in the evidence. A default value is outside
the supplied argument set. Recheck on any change to parameter kind, caller
evidence, owner, overloads or type rendering.

The [Shop fixture replay](../../verification/lean/caller_output_test.rb)
runs Parameters.types and Signatures.of with synthetic private methods,
then parses checkout.rbs. It accepts only a unique private instance
declaration with one named positional parameter, no required block,
and the String or String-plus-nil fragment. The fact injection, calls,
input types, RBS parser and decoder are trusted. No application-level
caller closure, body result or published coverage is established.

A required positional after an optional currently yields *untyped.
The installed RBS parser accepts (?::String x, ::Integer z) with one
optional and one trailing parameter. Check the type checker's call
semantics and actual output impact before changing the writer.

### Trailing required parameters as fixed overloads

[TrailingOverloads.complete, uniqueVariant and positions](../../verification/lean/TrailingOverloads.lean)
cover ordinary positional parameters without rest. For each k from zero
through the number of optionals, emit the leading required parameters,
the first k optionals as required, then every trailing required parameter.
Keep their types in that order. Exactly one alternative has each accepted
arity. Its offsets agree with greedy Ruby binding. Recompute on any
signature or evidence change.

For f(x = "", z), use (Integer z) and (String x, Integer z).
The single RBS spelling (?String x, Integer z) parsed but both tested
checkers rejected f(1) and missed f(). Keep the production fallback
pending checks of method definitions, default evaluation, generated
blocks, forwarding, untyped inputs and downstream overload selection.
The theorem concerns counts and offsets. The hand-written signatures
in the [checker experiment](../../verification/lean/trailing_overloads_test.rb)
do not establish writer correctness. No measured application gain.

### Defaults in a projected return

[TrailingDefaults.body_iff](../../verification/lean/TrailingDefaults.lean)
characterizes the abstract result of returning an optional parameter
unchanged across fixed positional alternatives. For zero-based slot i,
check the supplied type and every normal default result for prefix
lengths zero through i. A String input does not establish a String
return for x = nil. Recheck when the default, earlier bindings, slot
order, input type or body changes. Assume a common supplied domain and
sound default domains per prefix. No effect or exception claim.

[Definition experiment](../../verification/lean/trailing_definitions_test.rb)
shows why passing caller tests alone cannot authorize a writer change.
Keep the overload proposal experimental. No production integration.

### Grounded forwarding cycles

[CallerRoots.exactFlow, nonempty and extend](../../verification/lean/CallerRoots.lean)
characterize finite reachability per (parameter, atomic alternative).
Require each fact to be an external root or derived from an earlier
fact by identity forwarding. Require closure under every edge and every
root, a nonempty result for each requested slot, and no unresolved
input in the submitted slice. Emit the derivation in discovery order.

A cycle seeded only with String can propagate String but cannot justify
Integer. A rootless cycle cannot support a requested slot. With roots
and targets unchanged, adding edges preserves the certificate exactly
when the existing facts are closed under them. Rebuild on deletions,
retargeting, new unknowns or changed seeds.

Trust complete caller discovery, correct slots, stable binding and
sound root tags. A block variable is not itself evidence of yield type.
No transforming edges or implicit conversions. The theorem establishes
graph reachability, not concrete execution of each edge. Research only,
without generated RBS or application coverage credit.

### Single-value block forwarding

[YieldSource.array_wrapper, tap_safe and wrapper_safe](../../verification/lean/YieldSource.lean)
separate the source of a value from forwarding it unchanged.
For standard Array#each and Array#map, read index i from the array at
step i. Require the element invariant at each read. For standard tap,
use the receiver itself. Only claim a type for yielded arguments,
without claiming a return, a yield count or termination.

The [reader](../../verification/lean/yield_source.rb) recognizes
`def relay(xs); xs.each { |x| yield x }; end` and map or tap variants.
Require fixed dispatch at both calls, a single ordinary receiving
parameter, the same local binding at yield, no intervening mutation of
that binding and stable type evidence. Recheck after changes to any of
these. Reject destructuring, trailing commas, splats, extra statements
and alternate yield sites. A selector name alone proves no contract.
For custom iterators supply an independent yield contract. A mutable
array initially containing strings can yield an integer appended by a
block via another reference. Freezing the array does not freeze elements.

Extraction, actual method identities, source snapshots and external
type evidence remain trusted. No gem integration or RBS coverage credit.

### Block arguments and missing blocks

[YieldOutput.checked](../../verification/lean/YieldOutput.lean)
requires every possible producer tag to be admitted by the one block
parameter. A wider type is sufficient here. It also requires a mandatory
block or independent evidence that no yield site is reached when the
block is absent. The latter must cover every allowed input. An empty
array succeeding without a block cannot justify omission for all arrays.

[Replay](../../verification/lean/yield_output_test.rb) uses three synthetic
Shop methods, injected parameter decisions and Signatures.of. The current
optional untyped blocks supply no certificate. Replacing only the block
parameter type still fails when a missing block can reach yield. Requiring
a block is conservative and can exclude successful empty calls. It is
not a behavior-preserving change by itself.

Trust producer tags at each yield, standard dispatch, binding identity,
RBS extraction and trace coverage. A required String block on an array
relay still needs protection against alias writes during iteration.
No claims about block results, termination, other exceptions, caller
compatibility, production integration or application coverage.

### Optional blocks guarded by block_given?

[YieldGuard.exact and direct](../../verification/lean/YieldGuard.lean)
compute whether execution without a block avoids every yield attempt.
The direct proof constructs the argument trace for one unchanged formal
and checks its type against YieldOutput. No externally supplied bound on
the number of sites is needed for this subset.

[Reader](../../verification/lean/yield_guard.rb) accepts an instance
method with one required positional parameter, nil, bare return, yield
of that parameter, sequences and if/unless on bare block_given?.
A return unless block_given? protects the suffix. A guarded yield
followed by an unconditional yield fails. Reject ensure, reassignment,
other predicates, forwarding and argument expansion.

Require standard Kernel#block_given? in this method frame, stable local
and type evidence through callbacks, faithful extraction and normal
block continuation for the full trace. Recheck dispatch after overrides
or mixin changes. No body result, exception freedom, application count
or production integration claim.

### Guards around iterators

[YieldRelay.universal](../../verification/lean/YieldRelay.lean) proves that
the outer guard avoids every missing-block yield for arbitrary finite
producer traces exactly when the absent path skips all invocations.
One nonempty trace suffices to refute a claim based on empty samples.
This equivalence quantifies over arbitrary traces. A producer independently
proved always empty could satisfy a weaker condition.

The arrayRelay and tapRelay theorems combine this guard with the block
argument contract. The [reader](../../verification/lean/yield_relay.rb)
allows sequences, bare returns and outer block_given? branches around
one kind of iterator forwarding a single unchanged argument. Reject mixed
selectors, direct yields and guards inside the iterator. Trust standard
dispatch, unchanged binding, correct trace extraction and valid producer
types throughout the iteration. A guard does not protect element types
against alias writes. No return or termination guarantee, product change
or application coverage claim.

### Array writes and concatenation before a yield

[ArrayWrites.preserves_iff, reads_safe and concat_reads](../../verification/lean/ArrayWrites.lean)
derive the iterator invariant from the initial tags and a complete log
of writes to resolved identities. A push must add an allowed tag.
A nonnegative indexed write must also allow nil if the index exceeds
the current length. At exactly the length there is no gap. A shift or
clear preserves the invariant. Writes to another array do not change
this array's slots. Recompute lengths after every edit.

For standard Array#+, require both operands to satisfy the proposed
element predicate at concatenation. Empty operands contribute no tags.
A known first element cannot justify an unknown tail. The outer result
is fresh but referenced elements are shared. Track writes through aliases
of the result. No claim about mutable element contents or coercion via
to_ary. Require actual arrays, fixed dispatch, completed operations,
accurate identity and read coverage. Reject unknown effects. The check
can refuse a temporary violation even if a later write repairs it before
the next read. No production integration or RBS coverage credit.

### Reading a known prefix with an unknown suffix

[ArrayPrefix.boundary and result](../../verification/lean/ArrayPrefix.lean)
show that before edits, a nonnegative index has a fixed tag for every
possible suffix exactly when it is inside the known prefix. This
justifies first or [0] on a nonempty prefix, never an all-elements
contract from the head alone.

After resolved writes, shift consumes one known position, push preserves
an open prefix, assignment at its boundary extends it, and clear closes
the array. Unknown and a known nil are distinct. A write beyond the
boundary may leave a known island that this prefix model cannot express.
Recompute on dispatch, alias, input or write changes. Trust standard
Array operations, complete writes, stable tags and normal execution.
No negative indices, coercions, implementation or RBS coverage claim.

### Replacing yield with yield nil

[YieldNilDiff.exact and all_callers](../../verification/lean/YieldNilDiff.lean)
classify block entry for zero arguments versus one explicit nil.
Ordinary ignored arguments, one ordinary parameter and a pure nil default
have equal bindings. A missing block fails in both cases. A rest parameter
sees [] versus [nil]. A non-nil default changes the binding. Strict zero
and one parameter lambdas reverse acceptance in opposite directions.

This is a binding and error-category comparison only. Require known
consumer shapes and a complete set of reachable receivers before applying
a universal claim. Reject unknown blocks, destructuring, keywords and
unmodeled effects. Recheck after changes to the block, defaults, call
graph or dispatch. Prove purity or compare effects separately before
using equal bindings to justify a change. No merge authorization.

### Effects of skipping a block default

[YieldDefaultEffects.exact and basis](../../verification/lean/YieldDefaultEffects.lean)
compare omitted input with explicit nil for a single optional block
parameter. Observe entry binding or failure before entry, final natural
number state and ordered event tags. Equality requires normal nil,
restored state and no events. Any common continuation using only these
observations then agrees.

Only constant assignments, zero tests, event emission, constant results
and one failure category are modeled. Zero and two distinct positive
initial states suffice for the universal comparison. Until assignment,
all positive states follow the same branch. After a constant assignment
the original state is inaccessible, so two distinct initial values
cannot both be restored. Do not generalize this shortcut to other tests,
saved state, external reads, exceptions with payloads or concurrent
observers. A temporary write may be visible outside the model. No AST
certificate, application coverage or automatic merge decision.

### Rails format registration and selection

[FormatSelection.fetched and covered](../../verification/lean/FormatSelection.lean)
model a fresh block-only Collector. Under a fixed negotiated key, the
first registration for that key wins, otherwise use the first wildcard.
A selected normal result belongs to the union of registered result tags.
A bare, untouched variant collector contributes nil even if a wildcard
has a handler. No matching registration gives no certificate.

Require verified registration dispatch and exhaustive registration
order, no escaping collector, alias writes, nested registration, variant
changes, nonlocal exits or argument-taking handlers. Only ordinary
zero-arity handlers with sound normal-result tags are modeled. Resolve
actual MIME identities before comparing keys. Reject arbitrary sends.
An instance_exec returning a string can register an integer handler.
Do not infer from the registration expression's own result.

The [replay](../../verification/lean/format_selection_test.rb) sets the
format directly. Negotiation, controller hooks, extraction, receiver
identity, handler results and generated signatures remain external.
Recheck on changes to any of these or the dependency version. The
experimental FormatArms rule needs stronger dispatch guards before use.
No production change or verified coverage credit.

### Checking a format union against registrations

[FormatOutput.normal](../../verification/lean/FormatOutput.lean) proves
that a candidate union containing all registered normal result tags
covers any modeled selection. Duplicate registrations can make this
sufficient condition stricter than necessary. The [reader](../../verification/lean/format_output.rb)
screens standalone parameterless instance methods with a single
respond_to block and direct bare or literal String/nil html, json and
any registrations. Reject nested registration, arguments, variants,
reassignment, arbitrary sends and effects. Recheck on edits to the
body, MIME table, dispatch, variants, controller hooks or dependencies.

The [controller replay](../../verification/lean/format_output_test.rb)
uses actual FormatArms.type with a supplied respond_to dispatch fact
and parses its RBS type. This checks the rule's result before emission.
Trust extraction, resolved APIs and correspondence of literal tags.
Real Accept negotiation is sampled, not formally verified. The
experimental rule itself accepts a broader language than the screen.
Do not enable it or count whole-method verification on this evidence.

### An ivar assignment before format selection

[FormatPrefix.prefix_frame and normal](../../verification/lean/FormatPrefix.lean)
reuse CoreRuby.Eval and heapClassStable_writeIvar. On a normal assignment,
the store preserves heap classes and the modeled dispatch tables. The
right-hand side must separately preserve those properties. Given a suffix
contract for every resulting framed state, the selected normal result
is covered by the checked union. The frame permits changed ivars. It
cannot establish stable request, variant, response or hook behavior.

The [synthetic test](../../verification/lean/format_prefix_test.rb)
shows how a singleton override during the RHS invalidates an assumed
target. Recheck the complete evaluation path, including nonlocal exits
and all dependencies of the suffix contract. No proof of the AST bridge,
concrete Rails dispatch or emitted signatures. Keep the rule experimental.

### Render after format selection

[Journal and replay](2026-12/21.md#which-render-sources-matter-after-format-selection).
[FormatRender.selected_normal](../../verification/lean/FormatRender.lean)
proves String on normal return under fresh collector selection, faithful
handler IDs, standard forwarding and assignment, and safe effective
sources for every registered handler on every relevant input. String
before stream passes. A winning Array renderer fails. Recheck on changes
to registrations, reachable control flow, renderer registry, lookup,
options, view or wrappers. Generate should retain the conservative
contract until these obligations can be supplied. Model proved, synthetic
observations only, no new production or RBS connection.

### JSON render without callback

[FormatJson.json_normal](../../verification/lean/FormatJson.lean)
composes all-JSON selection with the render rule. Verify effective
renderer, absence of callback, standard kind_of? and either String input
or safe encoding with fallback. Recheck on changes to encoder dispatch,
options, input types or any render dependency. A String bypasses to_json.
A custom to_json returning Array defeats unconditional inference.
[Evidence and scope](2026-12/21.md#does-a-json-option-imply-a-string).
No generated signature certified. Keep inference conditional.

### Hash encoder dispatch

[FormatEncoder.hash_normal](../../verification/lean/FormatEncoder.lean)
covers a selected Hash render under the JSON rule and effective standard
coder route. Trust normal native dump and final encoding as String.
Nested as_json need not itself return String. Custom encoders can return
Array. Invalidate on writer attempts including exceptions, cache or
method changes and option changes. [Three-route replay](2026-12/21.md#which-encoder-does-a-hash-actually-use)
is synthetic. Keep the seven static candidates outside verified counts.

### Encoder proof reuse

[EncoderReuse.reuse](../../verification/lean/EncoderReuse.lean) preserves
the standard encoder premise for an unchanged route over a complete
sequential write trace with matching epochs. Require uninterrupted
observation and quiescent endpoints. Same-class replacement and failed
installation both invalidate. [Synthetic replay and missed write](2026-12/21.md#can-a-proof-survive-encoder-replacement)
show why matching epochs alone cannot authorize reuse in an open app.
No production or generated RBS connection.

### Stable reads through frozen graphs

[FrozenReads.stable](../../verification/lean/FrozenReads.lean) permits
indexed read reuse for a pinned root with a complete frozen reference
closure under modeled stores. Shared cycles qualify. A mutable child,
rebound root or unmodeled read requires new evidence. [Ruby and Lean
replay](2026-12/21.md#can-frozen-dependencies-replace-a-write-log)
covers synthetic Array slots only. No encoder or generated method credit.

### Definition and call evidence across edits

[EvidenceBinding.transfer](../../verification/lean/EvidenceBinding.lean)
requires singleton keys in both snapshots and equal complete dependency
payloads. Count all definitions including unshaped siblings. Reject
missing or ambiguous call anchors even if a definition is unique.
[Eight synthetic checks and four-app scan](2026-12/21.md#can-line-keys-bind-evidence-across-edits)
exercise the direct scanner. Checker completeness and generated RBS
correspondence remain open.

### Call range consensus

[CallAnchor.consensus](../../verification/lean/CallAnchor.lean) accepts
one static site with nonempty unanimous observations. Normalize full
expression spans to character columns. Reject mixed evidence and
rebind on source or checker changes. [Two checker replays and static
survey](2026-12/21.md#does-the-checker-preserve-the-call-range).
The production Parameters::Call omits columns. No receiver or output
type certification follows from this rule alone.

### Conditional block argument forwarding

[YieldBranch.checkedBranch](../../verification/lean/YieldBranch.lean)
preserves producer tags through skipped and taken visits for a stable
single binding. Require an outer block or a dominating presence guard.
[Memory transport counterexample](2026-12/21.md#what-can-a-conditional-yield-promise)
shows why request receiver type alone cannot establish HTTPResponse.
No result or effects claim. Production evidence pending.

### Branch-local writes before forwarding

[YieldSplit.inputs and absent](../../verification/lean/YieldSplit.lean)
separate stable inputs from missing-block behavior. Permit skipped-arm
writes under fresh binding, test stability and no reentry. Exclude
implicit forwarding through ellipsis. [Fixture and measurement](2026-12/21.md#does-a-write-on-the-skipping-branch-matter)
cover one static candidate and no certified signatures.

### HTTP wrapper output replay

[Dual-checker replay](../../verification/lean/http_output_test.rb)
links the experimental scanner and decision to emitted Shop fixture RBS,
Lean block checking and one recheck of the method. Supplied outer
parameters must remain supported. Invalidate after receiver withdrawal.
[Results and open premises](2026-12/21.md#does-the-generated-http-block-input-survive-rechecking)
are conditional on the external Generate revision. No app coverage credit.

### Recheck stability with fixed inputs

[YieldRecheck.uniqueStable](../../verification/lean/YieldRecheck.lean)
checks both prior block decisions for each fixed environment. Recompute
after parameter or checker changes. [All eight synthetic tables](2026-12/21.md#is-block-rechecking-independent-of-the-previous-decision)
stabilized, including the insufficiently constrained request case.
Keep stability separate from runtime evidence and joint convergence.

### Self-supporting block decisions

[YieldCycle.rootless and selfSupport](../../verification/lean/YieldCycle.lean)
separate closure from independent support. After removing a seed,
rebuild derivations before reusing a cyclic set. Only unary implications
are modeled. [Two-checker experiment](2026-12/21.md#can-a-block-type-support-its-own-receiver)
against ad0fbfd4 exercises two initial decisions and an independent
receiver control. No production cache or runtime claim.

### Dynamic definitions and joint support

[DefinitionEffects.excludesThreat](../../verification/lean/DefinitionEffects.lean)
requires per-context exclusion plus closed hook effects. Invalidate on
lookup, loading, selector or callback changes. [JointSupport.exactSet](../../verification/lean/JointSupport.lean)
checks complete positive derivations with conjunctive premises and
independent alternatives. [Fixtures and four-app census](2026-12/21.md#can-a-definition-be-excluded-without-resolving-both-dimensions)
do not establish application-specific bounds or enable production rules.

[JointEffects.protectedLookup](../../verification/lean/JointEffects.lean)
connects the two rules for a supplied inventory under explicit rule
validity and per-site binding premises. Missing hook evidence blocks
reuse. [Scope](2026-12/21.md#can-a-joint-certificate-cover-every-supplied-site).

### Loader prepend selector bounds

[PrependSelectors.preserved](../../verification/lean/PrependSelectors.lean)
preserves first lookup under an added prefix whose complete entry set
excludes the selector. Recheck on dependency, callback, generation,
ancestry and method table changes. [Two candidate shapes and loader
fixtures](2026-12/21.md#can-a-loader-prepend-be-bounded-by-source-selectors).
No application exclusions verified.

### Observing added lookup layers

[PrefixInventory.allMiss and necessary](../../verification/lean/PrefixInventory.lean)
use visibility lists and explicit undef observations above a stable
suffix. Reject missing evidence, reordered ancestors and changed public
entries. [36 synthetic calls and two invalidation controls](2026-12/21.md#which-runtime-observations-can-rule-out-a-prepend-entry)
do not establish continuation or runtime behavior equivalence.

### Super across inserted layers

[SuperInventory.insert](../../verification/lean/SuperInventory.lean)
preserves a fixed-selector continuation path across certified misses
at any depth. Revalidate definition identities and continuation flags.
[12 insertion cases and an ancestry counterexample](2026-12/21.md#does-the-same-public-entry-preserve-super)
separate lookup reuse from result preservation. No application credit.

### Return preservation along super

[SuperResult.preserve](../../verification/lean/SuperResult.lean) requires
a fixed pure expression grammar, matching potential dispatch and stable
old reads. [FallbackDiff.exact](../../verification/lean/FallbackDiff.lean)
allows branch changes for scalar result comparison. [625 synthetic
comparisons](2026-12/21.md#when-does-a-preserved-super-path-imply-the-same-result)
include equal results with different parent calls. Exclude side effects,
unmodeled reads and identity observations from reuse.

### Effect-sensitive fallback edits

[FallbackEffects.exact and observed](../../verification/lean/FallbackEffects.lean)
classify truthiness to nil-only edits under stable reads, ordinary nil?
and a supplied parent outcome. Preserve state and emitted events even
when callers see the same return. [160 synthetic pairs and a four-app
zero-match result](2026-12/21.md#when-can-a-nil-only-fallback-hide-a-parent-effect)
give no application change certificate.

### Constructor write order

[ConstructorOrder.exact](../../verification/lean/ConstructorOrder.lean)
compares a silent assignment before and after super from a Class#new
caller. Recheck on parent dispatch, field access, assignment effects,
escape and exception changes. [48 synthetic pairs and nine syntax
candidates](2026-12/21.md#can-an-initializer-move-a-field-write-across-super)
give no production safety or type coverage credit.

### Freezing during initialization

[ConstructorFreeze.exact](../../verification/lean/ConstructorFreeze.lean)
requires post-super writability on normal return and tracks the receiver
exposed by FrozenError. [96 synthetic pairs and nine parent candidates](2026-12/21.md#what-if-super-freezes-the-new-object)
do not certify runtime parent dispatch or RHS effects.

### Child dispatch during initialization

[ConstructorDispatch.selected](../../verification/lean/ConstructorDispatch.lean)
combines a resolved helper with disjoint fixed writes. Invalidate on
overrides (including private), aliasing effects, freeze, changed arguments
or observable intermediate states. [Two static write projections](2026-12/21.md#which-initializer-writes-commute-under-child-dispatch)
passed the commutation check. Actual dispatch remains open.

### Bare super and field retention

[ConstructorDispatch.forwarded](../../verification/lean/ConstructorDispatch.lean)
checks one unchanged required positional through both bindings and disjoint
stores, including helper non-overwrite. Reject optional parameters, local
mutation and uncertain targets. [Two projections](2026-12/21.md#does-the-forwarded-value-survive-the-helper)
are conditional heap results only. No generated signature or merge credit.

### Public selection through inherited visibility

[PublicForward.certified](../../verification/lean/PublicForward.lean)
requires first-entry public access in addition to a body winner. Invalidate
on changed visibility even with unchanged body. [48 synthetic cases](2026-12/21.md#can-a-body-certificate-survive-an-access-change)
exercise delegation. No fallback or emitted RBS guarantee.

### Reusing public dispatch after a visibility edit

[PublicForward.reuse](../../verification/lean/PublicForward.lean) assumes a
stable underlying winner. Recheck access after ancestor edits, even for
a repeated public declaration. Compare handler targets on denied paths.
[27 synthetic triples](2026-12/21.md#when-does-an-inherited-visibility-edit-redirect-a-call)
cover both directions of redirection. This certifies route identity only.

### Partial handler chains

[PublicForward.routeComplete](../../verification/lean/PublicForward.lean)
checks all completions for fixed direct lookup and handler chain length.
Unknown before a handler blocks certification on fallback. An explicit
undef barrier proves lookup absence only. [Five computed calls](2026-12/21.md#can-incomplete-fallback-evidence-certify-a-route)
lack sufficient evidence from syntax. No RBS credit.

### Comparing finite dynamic selectors

[SelectorRoutes.preserved](../../verification/lean/SelectorRoutes.lean)
checks lookup per name under a common pinned path and stable selector.
Invalidate on bound, wrapper, target or effective access changes. Matching
unordered target sets is insufficient. [81 ordered pairs](2026-12/21.md#can-two-computed-calls-reach-the-same-set-but-disagree)
are synthetic route comparisons only.

### Correlated handler evidence

[SharedHandlers.preserved](../../verification/lean/SharedHandlers.lean)
permits shared unknown slots across snapshots with independent equality
evidence. Use fresh keys on uncertainty or redefinition. [Empty prepend
and replacement controls](2026-12/21.md#can-a-shared-unknown-handler-survive-a-lookup-edit)
check route reuse only. No runtime key extractor or application credit.

### Handler super dependencies

[HandlerPath.preserved](../../verification/lean/HandlerPath.lean) checks
entered IDs including unresolved prefixes for a supplied delegation map.
Keep tails after shared unknown slots. [Two of six include edits](2026-12/21.md#does-the-first-handler-determine-the-super-path)
changed traces despite unchanged first handlers. Synthetic only.

### Input conditions for delegated edits

[GuardedHandler.changed](../../verification/lean/GuardedHandler.lean)
characterizes trace divergence after a common prefix of exact name and
arity guards with unchanged forwarding. Reject argument mutation and
unknown bodies. [Nine of twelve synthetic inputs](2026-12/21.md#which-inputs-expose-a-deeper-handler-edit)
changed the log while returning the same symbol.

### Projecting a guarded handler

[HandlerSource.correct](../../verification/lean/HandlerSource.lean) connects
projected selector and rest tests to GuardedHandler. The
[Prism reader](../../verification/lean/handler_source.rb) requires a literal
return and unchanged bare forwarding. [30 observations and 13 exclusions](2026-12/21.md#can-a-handler-guard-be-extracted-from-a-ruby-definition)
test the trusted projection. No app dispatch or signature credit.

### Reflection guard and delegation

[RespondBranch.exactStep](../../verification/lean/RespondBranch.lean)
requires separate guard and second-read lookup evidence for the
[CommandRecorder pattern](2026-12/21.md#what-does-a-positive-respond_to-guard-guarantee).
A positive answer can still reach method_missing. Recheck receiver and
reflection hooks. Four release observations, no application dispatch credit.

### Reflection edits and receiver identity

[ReflectionEdit.reuse](../../verification/lean/ReflectionEdit.lean)
requires post-guard receiver identity even on a negative answer when
that state is observable. Invalidate on hook effects and mutable delegate
reads. [24 combinations and three hook observations](2026-12/21.md#can-a-negative-reflection-answer-still-change-state)
use a real recorder with synthetic delegates. Hook outcomes remain inputs.

### Stability through the second delegate read

[DelegateWindow.recheck](../../verification/lean/DelegateWindow.lean)
checks every prefix of a supplied edit sequence after a positive guard.
Endpoint equality misses temporary replacements. [Twelve synthetic reads](2026-12/21.md#are-matching-endpoints-enough-for-a-second-delegate-read)
exercise the release recorder. No automatic event completeness or app credit.

### Order-independent delegate checks

[DelegateWindow.unordered and bounded](../../verification/lean/DelegateWindow.lean)
cover arbitrary finite sequences of supplied component overwrites.
State-dependent writes need coverage across the whole observation class.
[85 words and 16 pools](2026-12/21.md#can-the-order-of-delegate-edits-be-forgotten)
illustrate the distinction. No inferred write bound or application credit.

### Partial overload assembly before withdrawal

[Candidates.arm_iff and verified](../../verification/lean/Candidates.lean)
connect authorized partial rows to one assembled signature used throughout
withdrawal and emission. [Writer controls](2026-12/21.md#can-a-partial-contract-survive-as-one-verified-method)
include fallback ordering and whole-key removal. No credit per arm.

### Bounding conditional writes

[ConditionalEdits.preserved](../../verification/lean/ConditionalEdits.lean)
covers syntactic writes in both branches under pure guards and fixed
effects. [Nine ordered pairs](2026-12/21.md#can-conditional-writes-be-bounded-without-running-the-branch)
include two conservative rejections. Template lowering is fixture-specific.

### Propagating a handler guard

[ConditionalEdits.correct and refined](../../verification/lean/ConditionalEdits.lean)
preserve the modeled edit log and certify prefix stability from a consistent
initial fact. [Pairs and triples](2026-12/21.md#can-guard-propagation-recover-the-two-withheld-pairs)
recover both withheld pairs only with evidence of initial absence.

### Joining branch facts

[ConditionalEdits.mergeExact](../../verification/lean/ConditionalEdits.lean)
keeps only a common known fact. [Six two-start programs](2026-12/21.md#what-survives-a-branch-join)
exercise handler installation and removal. Local membership remains a
fixture-specific premise.

### Local membership versus body lookup

[HandlerMembership.impossible and guarded](../../verification/lean/HandlerMembership.lean)
show why visibility evidence is required and how to retain both branches
when missing. [24 class variants](2026-12/21.md#can-body-lookup-recover-local-membership)
exercise public, protected and private entries. No application credit.

### Membership below prepended modules

[HandlerMembership.relocated and hidden](../../verification/lean/HandlerMembership.lean)
require a refreshed origin offset and stable local entry. A winning
prefix does not identify that entry. [56 synthetic setups](2026-12/21.md#does-prepending-a-handler-change-the-local-membership-test)
check local listings and handler traces separately.

### Rechecking cached class offsets

[HandlerMembership.valid and stale](../../verification/lean/HandlerMembership.lean)
require unique live identity and fresh listing evidence. [Four repeated
module setups](2026-12/21.md#can-stale-origin-offsets-look-valid) show why
matching listing bits cannot validate an old position.

### Agreement across repeated frames

[OccurrenceAgreement.nextExact](../../verification/lean/OccurrenceAgreement.lean)
permits one-step super reuse across a complete nonempty set of current
positions with identical next bodies. [Twelve repeated-module setups](2026-12/21.md#can-repeated-occurrences-agree-without-locating-the-active-frame)
show that deeper calls can still diverge.

### Replaying a complete super continuation

[OccurrenceResult.replayAt](../../verification/lean/OccurrenceResult.lean)
requires a common path and unchanged previously read values. [18 route
setups and 32 pure calls](2026-12/21.md#when-do-repeated-frames-share-a-complete-continuation)
separate next-body agreement from suffix and result preservation.

### Unexecuted super suffixes

[ExecutedSuper.preserve](../../verification/lean/ExecutedSuper.lean)
allows changed suffixes behind a truthy read with stable executed body IDs
and read values. [64 paired inputs](2026-12/21.md#can-an-unexecuted-super-suffix-change)
distinguish path reuse from accidental return equality.

### Guard-only reads

[ExecutedSuper.changeExact](../../verification/lean/ExecutedSuper.lean)
permits falsey substitutions before the final returned read under the
same old-input path. [256 synthetic comparisons](2026-12/21.md#which-read-values-must-stay-equal)
recover eight additional result-and-read traces. Excludes field observers.

### Branch-only callers

[CallerDecision.exact](../../verification/lean/CallerDecision.lean)
requires successful pure evaluations and compares Ruby truthiness.
[256 comparisons and four static inventories](2026-12/21.md#what-can-a-caller-observe-through-a-predicate)
separate caller observations from source opportunities. Never use this
criterion for callers that return the value.

#### Short-circuit predicates

[PredicateTree.correct](../../verification/lean/PredicateTree.lean)
projects occurrence values to branch decisions and evaluation order.
[Evidence and exclusions](2026-12/21.md#which-predicate-operands-actually-run)
cover 17 candidate sites. Generate may use this for conditional paths
with independent operand evidence. Retain the original value for RBS,
since Ruby can return zero from `0 || x`. Recheck changes to dispatch,
grouping or evaluated operands. Research only.

[PredicateTree.eraseExact and reuseValues](../../verification/lean/PredicateReuse.lean)
characterize missing evidence and give a sufficient replacement rule
for a fixed tree. Use trace membership only after checking dependency
stability. [Synthetic deletion trials](2026-12/21.md#when-can-missing-evidence-be-ignored)
do not measure production cache hits.

[PredicateOperand.preserve](../../verification/lean/PredicateOperand.lean)
connects pure dispatch to branch reuse. Standard `!nil` is true.
An overridden `!` can return true on a truthy receiver. Require evidence
for the actual operator and recheck lookup after overrides or mixins.
[Operand counts and controls](2026-12/21.md#can-dispatch-evidence-justify-a-short-circuit-decision)
are structural, with no gem or RBS credit.

[Second-hop evidence](2026-12/21.md#would-searching-more-method-definitions-resolve-implicit-operands)
found no simple local operand bodies in 13 sites. Keep missing dispatch
unknown even when there is a unique name elsewhere.

#### Generated Boolean attribute predicates

[BooleanQuery.exact and preserveQueries](../../verification/lean/BooleanQuery.lean)
permit nil to false changes for branch observations under standard
query dispatch and a successful nullable Boolean public getter.
Invalidate on changes to getter, query, query helpers or type evidence.
A stored false can produce true through an overridden getter.
[Six fixture comparisons and six distinct candidate occurrences](2026-12/21.md#does-a-boolean-column-determine-a-generated-query)
use separate denominators. No production RBS linkage yet.

[Boolean query dependency controls](2026-12/21.md#which-method-changes-invalidate-a-boolean-query-observation)
track actual alias selectors, method identity and visibility within one
process. Reject a changed dependency even if its owner is unchanged.
A matching snapshot alone cannot certify the getter result.

[PredicateRecheck.exact, sound and audited](../../verification/lean/PredicateRecheck.lean)
support conditional reuse with explicit dependency inventories. Missing
getter evidence on an executed query blocks reuse even when every listed
check passes. [96 fixture trials and omission control](2026-12/21.md#can-a-stale-query-be-isolated-to-executed-operands)
require independently justified keys and decision stability.

[PredicateReads.soundReplay](../../verification/lean/PredicateReads.lean)
derives stability for pure programs whose inputs all pass through
modeled reads. Rebuild on program changes. A changed selector can
redirect the next read. [Controls and scope](2026-12/21.md#can-the-evaluator-derive-the-required-keys)
include 96 synthetic database trials, without production credit.

[PredicateLookup.sameTarget](../../verification/lean/PredicateLookup.lean)
records negative lookups through the first matching definition on a fixed
chain. Invalidate on earlier shadowing or a changed definition ID.
[60 controlled edits](2026-12/21.md#do-lookup-misses-belong-in-the-dependency-set)
check selection only. Track super separately.

[PredicateSuper.transfer](../../verification/lean/PredicateSuper.lean)
extends the read trace through executed super calls for pure fixed
bodies. [Eight insertion pairs](2026-12/21.md#which-later-definitions-can-a-super-call-observe)
show that the same entry owner can yield a different caller decision.

[PredicateChain.result](../../verification/lean/PredicateChain.lean)
allows insertion of known misses and pure unconditional delegates in
the zero-argument model. [64 edits and a four-app inventory](2026-12/21.md#does-adding-an-ancestor-preserve-the-predicate)
show why a write before super invalidates this rule. No strict matches
among 34 forwarding definitions.

[SuperWrite.newExact and separate](../../verification/lean/SuperWrite.lean)
compare moving a total silent field write across super. Preserve events,
exit and final state even on exceptional paths. Direct callers can also
observe the assignment value. [12 comparisons and application shapes](2026-12/21.md#can-a-field-assignment-move-across-super)
exclude frozen receivers and effectful right-hand sides.

[FrozenSuper.exact](../../verification/lean/FrozenSuper.lean)
refines constructor comparisons with receiver freezing. Even a
same-value delayed write can raise after normal parent completion.
[Eight Ruby outcomes](2026-12/21.md#what-if-the-parent-freezes-the-receiver)
include exceptional exits that skip the write.

[WriteOrder.normalExact and distinguish](../../verification/lean/WriteOrder.lean)
cover computations before a frozen write. Preserve evaluation order
and stop at the first failure. [64 edit pairs](2026-12/21.md#what-changes-when-the-assignment-computes-its-value)
include 11 differences visible only through events. Action extraction
from applications remains open.

[ArgumentPrefix.flatten and cutoff](../../verification/lean/ArgumentPrefix.lean)
cover modeled ordinary positional sends. Once an argument fails, later
arguments, dispatch and the store cannot contribute effects in this
subset. [128 controls and four extracted trees](2026-12/21.md#which-later-actions-disappear-after-an-argument-fails)
give no production RBS credit.

[SafeArgument.diff](../../verification/lean/SafeArgument.lean)
distinguishes skipped send effects from continuing work. A nil receiver
can still lead to a frozen write. False evaluates arguments.
[32 pairs and 203 source occurrences](2026-12/21.md#does-safe-navigation-skip-the-enclosing-assignment)
are separate from verified method counts.

[SafeChain.exact and comparisonBranch](../../verification/lean/SafeChain.lean)
separate an observable change to a second call from propagation of nil.
Standard nil equality with a non-nil silent operand preserves branch
truthiness when guarded, while false becomes nil. [Replay and inventory](2026-12/21.md#which-callers-distinguish-a-second-safe-send)
do not justify deleting argument effects.

[ComparisonUse.exact](../../verification/lean/ComparisonUse.lean)
tracks false versus nil through logical contexts. Only a left OR or
a final test hides the distinction in this subset. Require standard
nil equality and silent non-nil operands. [Two conditional instantiations
among 12 edges](2026-12/21.md#when-does-a-caller-hide-the-distinction-between-false-and-nil)
do not certify the application.

[ComparisonEffect.testExact, valueDiff and andExact](../../verification/lean/ComparisonEffect.lean)
include effects of a skipped operand. A non-nil return alone cannot
justify branch reuse. [Eight conditional contexts and 80 fixture pairs](2026-12/21.md#what-if-the-comparison-operand-is-a-call)
are separate from application proof counts.

[CandidateAvailability.absent](../../verification/lean/CandidateAvailability.lean)
excludes a key with no actual shape on any row after successful selection
and withdrawal checks. [Controller fallback overlap](2026-12/21.md#does-losing-one-controller-source-exclude-a-candidate)
still needs producer evidence. No relaxed emission comparison.

[EmissionScope.unique](../../verification/lean/EmissionScope.lean)
closes a potential gap between the surviving keys and the supplied
scopes. [Negative controls and producer regression](2026-12/21.md#can-a-survivor-disappear-from-the-list-of-checks)
distinguish logical definition count from full signature verification.

### Verified contract numerator

[EmissionScope.agrees_exact](../../verification/lean/EmissionScope.lean)
checks the [reported logical keys](2026-12/21.md#does-the-verified-numerator-name-exactly-the-checked-methods)
against surviving undeclared direct checks and full Registry shapes.
Generate must retain distinct logical keys even when routing through
interfaces. Result-only checks cannot substitute for a full shape.

[Implicit comparison operand inventory](2026-12/21.md#where-could-the-implicit-comparison-operands-come-from)
found six potential non-null column reads. Do not infer an unconditional
non-nil getter from schema syntax.

[AttributeRead.afterEdits](../../verification/lean/AttributeRead.lean)
tracks projected numeric cells in materialized attributes. Clean and
persisted flags alone do not certify a getter. [48 histories](2026-12/21.md#does-a-clean-persisted-record-guarantee-a-non-nil-comparison-operand)
also distinguish a branch observation from accessed_fields.

### Lazy first reads

[AttributeRead.firstExact](../../verification/lean/AttributeRead.lean)
allows a [probe-free initial observation](2026-12/21.md#can-measurement-change-the-first-read).
Do not infer absence of a getter call from an unmarked SQL NULL.
No inference promotion or merge eligibility follows.

### Prior getter evidence

[AttributeRead.prefixExact and lazyNull](../../verification/lean/AttributeRead.lean)
cover [stable projections with arbitrary getter and probe prefixes](2026-12/21.md#can-a-prior-getter-make-a-later-read-redundant).
For conditional use with field tracking, require numeric data and an actual
prior getter on the same row and field. Invalidate on writes or reload.

### Invalidation on clean rows

[reuseExact and cleanExact](../../verification/lean/AttributeRead.lean)
require fresh evidence after even a same-value setter. [Dirty checks](2026-12/21.md#does-a-clean-row-preserve-prior-read-evidence)
can restore a mark if they reach a pending assignment. Never use a clean
dirty flag alone to reuse an earlier access proof.

### Ordered dirty scans

[skipAfterScan and callerDiff](../../verification/lean/AttributeRead.lean)
require ordered preceding verdicts when a pending assignment may be read.
[SELECT order replay](2026-12/21.md#can-select-order-change-a-caller-branch)
isolates caller membership tests. Do not reuse for array equality.

### Field arrays and first elements

[visiblePerm, fullExact, swapExact](../../verification/lean/AttributeRead.lean)
separate [membership, first element and sequence](2026-12/21.md#can-rereading-make-setter-order-more-visible).
Preserve first assignment order for sequence consumers even after reread.

### Saved and pending changes

[SaveBoundary](../../verification/lean/SaveBoundary.lean) separates
[filtered predicate results across saves](2026-12/21.md#is-an-extra-clean-save-invisible-to-dirty-predicates).
Preserve omitted versus explicit nil keywords. Invalidate saved history
even after a clean save. The gem's bool signatures alone cannot prove this.

### Callback phase and count

[phaseDiff and commitView](../../verification/lean/SaveBoundary.lean)
model [two saves on one instance](2026-12/21.md#which-change-can-a-commit-callback-observe).
Changing callback phase can lose a predicate match. Even equal counts
leave timing, body effects and transaction visibility open.

### Commit receiver versus final row

[staleExact, sparseDiff and filtersExact](../../verification/lean/SaveBoundary.lean)
require [two instances with a common snapshot](2026-12/21.md#does-the-commit-receiver-describe-the-final-row).
Track load order, partial updates and callback selection independently.
A saved predicate describes the receiver, not necessarily final readback.

### Moving a load across a write

[jointExact](../../verification/lean/SaveBoundary.lean) characterizes
[readback and saved predicates together](2026-12/21.md#does-moving-a-load-across-a-write-preserve-the-observation).
Require read-your-writes and two successful unlocked saves. Equal final
values alone cannot establish preservation of the callback observation.

### Optimistic locking and load timing

[lockedExact, staleRollback, silentDiff](../../verification/lean/SaveBoundary.lean)
separate [skipped updates from version checks](2026-12/21.md#does-optimistic-locking-make-a-load-move-safe).
Require the actual update policy, version column and outer rescue boundary.
Success alone does not certify final value equality.

### Conditional callback observations

[gatedDiff](../../verification/lean/SaveBoundary.lean) requires
[stable eligibility at the final save and commit](2026-12/21.md#can-symbol-registrations-identify-dirty-predicate-phases).
Recheck condition dependencies after in-memory edits. Same-body links are
candidates only and do not establish dispatch or execution.

### Live conditions and saved pairs

[payloadExact and masked](../../verification/lean/SaveBoundary.lean)
compare [ordered transitions](2026-12/21.md#can-equal-callback-counts-hide-a-different-transition)
under independent guard outcomes. Equal counts do not certify equal
callback inputs.

### Repeated callback payloads

[historyExact](../../verification/lean/SaveBoundary.lean) permits arbitrary
[earlier saves](2026-12/21.md#can-matching-payloads-come-from-different-saves).
A matching transition can recur at another index. Preserve event origin
separately when the caller observes it.

### Callback origin

[originExact](../../verification/lean/SaveBoundary.lean) compares
[save indices and transitions](2026-12/21.md#which-save-produced-a-matching-pair).
Require no earlier reported changes even when the same values recur.
Empty reports do not certify absence of callback effects.

### Callback body entry

[entryExact and entryRefines](../../verification/lean/SaveBoundary.lean)
distinguish [body entry from reporting](2026-12/21.md#does-a-silent-report-mean-the-callback-did-not-run).
Require the same scalar history. Entry indices do not include phase or
the effects of evaluating registration conditions.

### Short-circuit dirty predicates

[SavePredicate.savedDiff](../../verification/lean/SavePredicate.lean)
requires [a stable prefix and a fresh occurrence](2026-12/21.md#does-entering-a-registered-method-reach-the-dirty-test).
Reuse only with evidence of normal evaluation and preserved dirty state.
An initial conditional alone cannot establish reachability of its right operand.

### Equal branches with different calls

[hiddenExact](../../verification/lean/SavePredicate.lean) isolates
[masked OR and AND suffixes](2026-12/21.md#when-does-a-suffix-hide-an-extra-call).
Check suffix effects and exceptions separately before treating an equal
decision as preserved behavior.

### Cumulative callback effects

[callerExact, hiddenCaller and repeatExact](../../verification/lean/SavePredicate.lean)
compare [caller observations after one and two saves](2026-12/21.md#does-a-changed-trace-imply-a-changed-caller-observation).
Require a total suffix transformer, stable decisions and no other writes
to the observed state. Recheck if the caller observes counts instead of
presence or if the suffix can raise.

### Raising suffix in after_save

[secondFailure and rollbackDiff](../../verification/lean/SavePredicate.lean)
characterize [second failure and persisted readback](2026-12/21.md#can-a-clean-save-roll-back-the-earlier-write).
Check rescue scope and transaction grouping even if the same exception
escapes. Do not transfer this rollback rule to after_commit.

### Ordered evidence blocks

[consume and greatest](../../verification/lean/ChunkPreservation.lean)
preserve a single global check after ordered reconstruction.
[Scale replay and counterexample](2026-12/21.md#can-lean-split-evidence-without-splitting-withdrawal)
cover dependencies spanning blocks. Require consecutive slices, unchanged
terms and first-match order. Never union per-block survivors. Recheck the
Ruby emitter and graph projection on changes to either.

### Finite dispatch under extension

[MixinFootprint.boundedCalls](../../verification/lean/MixinFootprint.lean)
requires [complete path and effect evidence](2026-12/21.md#can-bounded-dispatch-survive-extra-definitions).
Revalidate primitive lookup, selector binding, caller closure and boot
stability. Outside additions are safe only for the modeled hazard with
these premises fixed. Reject unknown prepend hooks and missing rows.

### Pin both stages of public dispatch

[MixinFootprint.selected](../../verification/lean/MixinFootprint.lean)
checks a [separate target snapshot](2026-12/21.md#does-a-pinned-public_send-determine-the-selected-body)
for every covered selector. Reject duplicate targets, changed visibility,
unknown prefix slots and receiver changes outside the snapshot. Require
independent evidence that the expected ID denotes the reviewed body.

### Reuse after a target lookup change

[MixinFootprint.staleExact and reuseExact](../../verification/lean/MixinFootprint.lean)
classify refreshed target snapshots for a previously accepted table.
Keep the receiver, primitive lookup, paths, effect graph and expected
definition IDs fixed. Recheck those premises separately before reuse.
A selector is stale exactly when some completion can miss its expected
body. This includes a missing snapshot and an unknown earlier slot.
An unknown suffix after the winner does not affect selection. An empty
stale list is equivalent to acceptance by the refreshed target checker.
No runtime change is implied by incomplete evidence. A new implementation
sharing a name must receive a new ID. Test controls in MixinFootprint
cover two selectors independently, both missing and both preserved.

### Rechecking changed caller inventories

[MixinFootprint.replayExact](../../verification/lean/MixinFootprint.lean)
proves equality with a full dispatch check after caller additions,
deletions and replacements. Require an accepted baseline, unchanged
primitive ID, target IDs and effect table, complete current paths and
fresh per-selector snapshots. Compare indexed old paths against the
current retained list, including entry bounds, final guards and lookup
slots. Recheck additions and all target winners. A stale index falls back
to full validation. An empty current inventory cannot authorize reuse.

Calling delta alone with a new selector marked retained can accept a
path outside the reviewed region. Use replay, and invalidate the baseline
when effect rows change. The 588 synthetic Lean comparisons include
unknown lookups and invalid indices. They establish no speedup or Ruby
caller completeness. Missing current paths remain an extraction risk.

### Independent direct caller inventory

[CallerInventory.noOmittedHit](../../verification/lean/CallerInventory.lean)
connects unique lexical occurrences to ordered evidence rows and the
bounded dispatch checker. Rebuild both inventories against one identical
file manifest and byte sequence. Require every execution to have a
lexical witness, every witness to have a faithful path, and independent
target and effect checks. Reject unmatched, duplicate or missing rows.

[The replay](../../verification/metrics/caller_inventory_replay.rb)
compares Ripper identifiers with Prism direct public_send positions.
Its unknown paths deliberately cannot pass dispatch validation. Symbol
forwarding can trigger a mismatch, while reflection through a string
can evade both inventories. Empty agreement is not caller closure.
Revalidate file scope, generated code and indirect routes separately.

### Indirect public_send spelling

[CallerInventory.dispatchExact](../../verification/lean/CallerInventory.lean)
follows strings and symbols through send and __send__. A known verdict
agrees with every modeled dispatch satisfying the supplied primitive
snapshots and selector facts at each hop. The first non-forwarding name
ends the chain. A negative verdict says nothing about calls inside that
method. A positive verdict identifies the requested name only. Check
public_send lookup and the eventual target independently.

[The replay](../../verification/metrics/reflective_inventory_replay.rb)
checks literal and dynamic cases plus replacement of each forwarding
primitive. Unresolved selectors, unsupported syntax and unpinned hops
cannot justify dropping a caller. Static corpus counts classify syntax
only. Require selector stability after argument evaluation, including
mutable strings. No reflection closure or application credit follows.

### Selector parameter origins and overwrites

[CallerInventory.finalPossible](../../verification/lean/CallerInventory.lean)
propagates one resolved selector binding into a dispatch path. Optional
writes join alternatives. Definite writes replace them. An unknown
optional write destroys a finite bound. Never intersect an overwritten
value with its original parameter bound. Require a covering entry set,
all writes in evaluation order through dispatch and sound right-hand
bounds. Model captured or reflective mutation conservatively.

[The origin census](../../verification/metrics/selector_origins.rb)
uses Prism lexical depth for direct local first arguments to send and
__send__. It reports possible binders only. A block parameter needs
yield evidence, a method parameter needs caller evidence. An each name
alone cannot establish collection contents or standard iteration.

### Guarded selectors from Array iteration

[EachSelector.dispatch](../../verification/lean/EachSelector.lean)
composes YieldSource.scan_safe and CallerInventory.finalPossible. For
one plain block parameter tested positively with is_a?(Symbol), the
initial symbol projection bounds the passing elements if each observed
array state introduces no new symbols. Apply intervening writes to the
bound before dispatch. Require ordinary iteration, actual Symbol identity,
faithful type tests and guard evaluation on the incoming binding.
Appending a new symbol during traversal breaks the premise.

[The static probe](../../verification/metrics/each_selector_replay.rb)
counts syntactic candidates only. A single local read does not prove
absence of aliases. Reject unmodeled mutation, multiple block parameters
and unresolved collection producers. No claim about actual target effects.

### Selector bounds under aliased writes

[EachSelector.checkedDispatch](../../verification/lean/EachSelector.lean)
uses ArrayWrites.reads_safe to discharge per-snapshot symbol containment.
An alias need not invalidate the bound. Check every write to the same
object, including indirect ones. Ignore a write only with evidence of a
distinct target. Preserve exact symbol identities, decode padding tag
zero as non-symbol nil, and cover all observed reads with replay states.
Reject unknown writes and unresolved identity unless separately bounded.

[Replay](../../verification/metrics/each_selector_replay.rb) compares 72
pairs of push, nonnegative indexed assignment, shift and clear on an
alias or a copy. A new symbol invalidates the invariant even if removed
before the next read. The checker is sufficient for selector containment.
It does not establish identical iteration order, termination, absence
of side effects, or that a rejected trace actually dispatches a new name.

### Explicit array uses before a guarded send

[EachSelector.framed](../../verification/lean/EachSelector.lean)
discharges the event check for any sequence of pushes of non-symbols.
The [Prism screen](../../verification/metrics/each_selector_replay.rb)
counts explicit uses between fresh allocation and the end of iteration.
It recognizes a standalone keyword hash push, including a conditional
one, when the statement result is discarded. A captured push result
can alias the array. Keep that case, other reads, visible reflection
and unknown mutations unresolved.

This is a syntactic screen. It cannot rule out earlier captured bindings,
implicit access, overridden push, each or is_a?, or an unmodeled write.
The theorem requires actual event coverage, faithful symbol tags and
the existing dispatch premises. Do not issue a method certificate from
a clean local use inventory alone.

### Lookup prerequisites for guarded Array iteration

[EachSelector.pinnedDispatch](../../verification/lean/EachSelector.lean)
combines the selector bound with independent pins for Array#each,
Array#push when reachable and is_a? on both Symbol and Hash receivers.
A Hash singleton override could admit an unexpected branch. Check the
actual receiver class independently of the predicate answer. A dead
push needs a separate reachability argument. Unknown lookup prefixes
invalidate a required pin, while unknown suffixes after the winner do
not affect selection.

[Replay](../../verification/metrics/selector_primitive_replay.rb) checks
162 synthetic combinations. Require exact receiver coverage at each
execution, stable definition IDs, standard primitive contracts, Symbol
constant resolution, read and write coverage and accurate post-guard
binding effects. The model does not certify these facts from a boot
snapshot. Revalidate after refinement, singleton or ancestor changes.
The result bounds possible selector paths, not the final method body.

### Importing guarded iteration lookup evidence

Run `ruby verification/lean/selector_evidence.rb MANIFEST.json ROWS.json`.
Supply an independently reviewed manifest and observations. Example
synthetic manifest and rows for a site where push cannot execute:

```json
[[12,34,56],false,[1,3,3,2]]
```

```json
[
  [[12,34,56],"iterate",["miss",1]],
  [[12,34,56],"symbolTest",[3]],
  [[12,34,56],"hashTest",[3]]
]
```

The stamp contains revision, execution and site identifiers in a shared
collision-free registry. Use unsigned 64-bit integers for IDs. The flag
means push may execute. The four expected definition IDs correspond to
iterate, symbolTest, hashTest and append in order. Include the append row
last exactly when the flag is true. A chain has at most 256 slots. An
integer identifies a body, "miss" continues, "blocked" stops and null
marks an unknown slot. Never truncate a longer chain to fit.

[rowsExact](../../verification/lean/EachSelector.lean) characterizes
acceptance by ordered membership, stamp agreement and the previous
standard lookup condition. A nonzero exit provides no certificate.
Agreement does not authenticate observations, establish complete
receiver coverage or prove stability after sampling. Pass one snapshot
only when it covers all applicable calls at that site. Keep the remaining
pinnedDispatch premises separate. No method or KPI credit follows.

### Multiple receiver contexts at one site

Use `ruby verification/lean/selector_evidence.rb --contexts MANIFEST.json ROWS.json`
when one snapshot cannot describe every receiver. Append an independent
ordered inventory of unique `[dependency, contextId]` pairs to the previous
manifest and replace each row's dependency with that pair. Use unsigned
64-bit IDs. Limit each inventory to 64 pairs, with every required dependency
represented. Reject larger inventories intact. Keep one stamp per site.

[contextDispatch](../../verification/lean/EachSelector.lean) proves the
pinned winner for an inventoried call whose actual chain fits its recorded
snapshot. A second iterator with a different first body invalidates the
batch. Dropping its row alone fails. Dropping both its key and its row can
pass if another iterator remains. Generate must justify inventory completeness
independently of the trace, including aliases and alternate dispatch paths.
Recheck on inventory, stamp, lookup or pin changes. Coverage remains unmeasured.

### Receiver coverage across conditional pushes

[reachableTest](../../verification/lean/EachSelector.lean) derives the lookup
result for any yielded tag from a checked inventory covering the initial
tags and every possible push tag. It composes array write preservation,
iteration and context dispatch. Repeated pushes and skipped branches are
allowed. A write targeting another array is irrelevant only given correct
identity resolution. Reject unclassified mutations of the receiver.

A Hash with a singleton override of `is_a?` can pass a Symbol test.
Class-only keys lose this distinction. Split tags by lookup context and
invalidate on singleton changes. The
[replay](../../verification/metrics/selector_evidence_replay.rb) checks
the missing alternate, conflicting body and standard-body control.
It uses synthetic pins. The contexts CLI alone does not check coversTests.
Source extraction of alternatives, tag-to-test mapping, actual snapshot
fit and standard iteration remain obligations. No application count changes.

### Source-derived test inventories

Run `ruby verification/metrics/each_selector_replay.rb ROOT...` on
local app roots. The Prism screen collects literal Symbol and Hash
occurrences plus explicit single keyword-hash pushes in the accepted
statement slice, including conditional pushes. Each tag is the byte
offset plus one within the file. Scope it to a revision, file and site.
Recompute after edits. Reject unresolved local uses and direct reflection.

Lobsters 264d589 had two candidates with 12 and 13 initial occurrences
and one possible append at the second site. CodeTriage b1041cb, Campfire
8a58768 and Writebook 45422f2 had no matches for this restricted pattern.
Lean accepted both full inventories and rejected all 26 single omissions.
Six synthetic checks include two conditional pushes. These are structural
checks against the same extracted inputs. They cannot detect a missing
AST occurrence. A source tag may represent several runtime objects.
Require a common lookup guarantee or split the tag before using it.
Hidden mutation, extraction fidelity and runtime dispatch remain open.
No methods are certified by this experiment.

### Independent receiver token replay

The each-selector replay now checks ordered pairs of element kind and
byte offset against [Ripper tokens](../../verification/metrics/receiver_tokens.rb)
before emitting the Lean controls. Ripper scans the original file and
tracks nested separators including interpolation. An unsupported inventory
or mismatch stops the replay. Both Lobsters sites agreed on all 25 initial
occurrences and the one conditional append. The other three roots had no
eligible sites. The 34 Lean inventory controls still pass.

This checks extraction within Prism-selected boundaries. Both paths
can miss a whole site, use incorrect boundaries or overlook nonlexical
writes. Token agreement supplies experimental evidence only. Next check
site discovery independently and compare the unmatched sets.

### Independent site discovery before filtering

[ReceiverSites](../../verification/metrics/receiver_sites.rb) compares
whole-file Ripper and Prism coordinates for local-variable receivers of
zero-argument each calls with literal blocks. Parse failure, duplicates,
missing, extra or shifted sites stop replay. Tests include multibyte
columns, safe navigation and equally sized but shifted inventories.

On the revisions above, both parsers found the same 33 sites in 516 files
(20 Lobsters, 7 CodeTriage, 5 Campfire, 1 Writebook). The Prism screen
classified 12 outside direct method statements, 17 without a single
preceding direct array assignment and 2 without the guarded send pattern.
The remaining 2 reached token replay. These are first rejection reasons.
The largest group motivates tracking receiver origins through locals
and parameters. Agreement covers only the stated syntax and file manifest.
The filters and allocation boundaries still depend on Prism. No new
runtime, RBS or method-level guarantee follows.

### Rest parameters as iteration sources

The 17 sites without a single direct array assignment split into nine
parameter hints (four required positional, two required keyword, three
rest), six calls, one conditional and one hash. These are syntax counts.
Nested writes may supersede any hint. No array guarantee follows for an
ordinary required parameter.

[RestReceiver](../../verification/lean/RestReceiver.lean) reuses Shape
and YieldSource. Given normalized positional arguments, a named rest
slot and sufficient arity, reserve trailing arguments, fill optionals
greedily and bind the remaining middle slice. For example,
`def f(a, b=nil, *xs, z)` receives an empty xs on three arguments
and only the third argument on four. Theorems bound and atIndex give
the arity equation and exact element positions. Under standard iteration
with every snapshot contained in the captured slice, reads proves that
each yielded tag came from the positional input. A push of a new value
breaks that premise. Also check default expression effects and rebinding.

[Replay](../../verification/metrics/rest_receiver_replay.rb) matched
Ruby on 270 calls across 27 signatures including arity refusals.
Keyword normalization, caller coverage, dispatch and source-to-model
correspondence remain external. The three rest sites are candidates only.

### Rest arguments after job delivery

[Job replay](../../verification/metrics/job_rest_replay.rb) found three
simple ApplicationJob perform bodies iterating a sole rest parameter in
Lobsters, with 2, 1 and 2 same-constant-spelling perform_later candidates.
Each passed one instance variable. No other root matched this narrow
shape. Constant spelling cannot establish dispatch or caller completeness.

[RestReceiver.jobRead](../../verification/lean/RestReceiver.lean) bounds
each observed tag by the union of possible delivered tags at captured
positions across supplied calls. Require a covered call, successful
position-preserving delivery under the supplied per-tag relation, standard
iteration and snapshots contained in the received slice. Reject unmodeled
serializers, changed argument ordering and unknown writes. Revalidate
after adapter, callback, lookup, class or caller changes.

Active Job 8.1.4.1 argument serialization with a JSON round trip matched
the candidate calculation for 49 ordered pairs of seven synthetic values.
A String subclass returned as String. Exact class preservation would
therefore be unsound. This experiment omits the queue and worker.
Next establish instance variable origins and model record reloading.
No application delivery, return type or method is certified.

### One record across a job boundary

All five argument reads had one earlier plain same-method assignment
by source position. Four were direct statements (two constant new,
one chained new and one chained build). One was a nested implicit call.
This does not establish dominance, persistence, absence of later writes
or even an Active Record receiver. Check save outcomes before inferring
a GlobalID and check worker visibility separately.

[reloadSame and reloadedRead](../../verification/lean/RestReceiver.lean)
model a fixed locator and model with a single key. The result preserves
exactly the optional observation at that key. Successful delivery bounds
each yield by the allowed observations of the worker-visible row under
a table invariant and stable iteration. The invariant is external.
Missing rows have no delivery in the model. Generation identity,
exception details, retries, callbacks and transaction visibility are
outside this observation.

[SQLite replay](../../verification/metrics/job_reload_replay.rb) used
one serialized GlobalID. An unchanged row returned 1, update returned 2,
deletion raised a deserialization error caused by RecordNotFound, and
reinsertion with the same ID returned 3. An unsaved record without an ID
failed serialization. These five controls exercise the argument codec
without running a queue. Record identity and enqueue-time field values
must not be inferred from a matching key.

### Visibility of a saved job argument

[visibleDiff and inserted](../../verification/lean/RestReceiver.lean)
connect SaveBoundary.save to reload. Model one attempted save at a
single key, an isolated reader and no competing writes. A changed
observation requires and suffices for successful persistence, commit,
a fresh worker snapshot and a changed stored observation. For a new key
and present payload the first three conditions suffice and are necessary.
The visibility rule is a model assumption. It abstracts away isolation
implementation, callbacks, replica lag and job scheduling.

[Two-connection replay](../../verification/metrics/job_visibility_replay.rb)
crossed insert/update, validation success/failure and commit/rollback in
SQLite WAL. All 24 reads agreed before transaction completion, under the
same reader snapshot afterwards and after refreshing. The default reader
transaction contended with the writer, so the replay explicitly opens a
deferred SQLite read transaction. These controls do not establish the
isolation policy of any application. Check the worker snapshot separately
even when enqueue runs after commit. Next inspect enqueue timing.

### Combining lookup and yield inference across rounds

[PinnedRelay.compose](../../verification/lean/PinnedRelay.lean) combines
MixinFootprint.selected and YieldRelay.checkedRelay. For a covered path,
revalidate effects, the expected body and its lookup chain against the
current environment. Supply an independently justified producer summary
for that body, complete callers, block presence and stable bindings.
The contract concerns one ordinary yielded argument and absent-block
safety. It says nothing about block results or other exceptions.

stableInputs supplies the subset premise across any finite number of
rounds if every current caller's possible tags are contained in some prior
summary. Recheck target selection and block presence even on equal tags.
On widening, recheck the contract. An uncovered caller yielding 2 defeats
a retained contract accepting only 1. A cycle cannot justify its own seed.
This proves conditional reuse, leaving convergence and extraction open.

In experimental revision 0a7786af, YieldInputs.decide filters uses by
reached target. Results.settled? compares block inputs but does not
itself validate resolution evidence. Workspace#unsettled clears block
inputs and retains equal decisions. Recheck dependent decisions after
withdrawal or invalidate them transitively before verification. No
individual application decision has been certified by this review.

### Withdrawal after a bounded relay round

[RelayWithdrawal.exactReplay](../../verification/lean/RelayWithdrawal.lean)
reuses Withdrawal.run for one fixed justification per claim. Key by slot,
value and evidence version. Enumerate mandatory dependencies even when
absent from the pool. Replay local checks against current sources, pins,
caller inventory and effects. Unknown keys must fail validation. Give each
premise a strictly lower natural rank than its conclusion. Rank describes
proof order, which may differ from iteration number.

Survivors are exactly claims with finite derivations respecting those
ranks and checks. The sound theorem lifts local semantic implications to
all survivors. A bad lookup removes both relay and downstream result.
An omitted caller fact also removes both. An independent fact survives.
A self-supporting loop fails even if its output type never changed.
Four Lean controls exercise these cases including invalid ranks.

Maximality is relative to the selected evidence. Alternative derivations
require new evidence. The checker cannot discover an omitted dependency
edge. The local rule for a relay still needs the premises of PinnedRelay.
No gem decision is certified until extraction and final RBS are linked.

### Missing caller evidence with stable relay output

Run `ruby -I/path/to/joint/lib verification/metrics/relay_input_replay.rb ROOT...`
with the experimental library from 0a7786af. The replay calls its actual
scan, block_sites, decide and settled? functions. Two synthetic caller
rows establish the baseline. Omitting one row or replacing it with an
unresolved error leaves the same block input and settled comparison.
Duplicating a row blocks the decision. RelayWithdrawal rejects all three
perturbations when both source sites are mandatory.

On the four roots above only Campfire yielded a wrapper pattern and
four literal caller keys. Five structural Lean controls checked the
full key set and each single omission. This does not establish that all
four calls resolve to the wrapper or that an application round loses
a row. The controls assume locally valid facts to isolate membership.

Account for each candidate with current typed dispatch evidence or
proof of disjointness. Recheck after lookup, source or caller changes.
The lexical screen can miss indirect calls. A complete manifest, target
pins, producer semantics and final RBS alignment remain outstanding.

### Arity exclusions for relay body entry

[RelayArity](../../verification/lean/RelayArity.lean) proves that every
unchecked candidate in an accepted inventory has a known shape that
raises argument error before the modeled body runs. Preserve diagnostics.
This does not prove lookup disjointness. Unknown shapes require separate
checks. Never infer shape from a splat length without evidence.

[Static replay](../../verification/metrics/relay_arity_replay.rb) with
the same experimental lib found two one-positional calls against two
required positions and a required keyword. The other two supply both
positions and that keyword. They still require dispatch evidence.
The four Lean comparisons check extracted syntax only.

Preload [relay_rounds](../../verification/metrics/relay_rounds.rb) before
the experimental CLI to compare observed call rows and decisions. An
isolated gem probe using 190 Campfire sources under lib with body typing
and both switches on reached two rounds. Both had four rows, two typed
and zero block inputs. Observed rows were unchanged. This probe lacks
the target bundle and cannot reproduce the separate seven-round Rails
sample. It provides no evidence about that sample's six joint decisions.

### When a deferred enqueue changes behavior

[RestReceiver.countDiff and queuedInsert](../../verification/lean/RestReceiver.lean)
model one successful adapter submission when invoked, two nested scopes
and an unconditional perform_later in the inner scope. Compare counts
inside the inner scope, after its exit and after the outer scope. Immediate
submission gives [1,1,1]. Deferred submission gives [0,0,1] on effective
commit and [0,0,0] otherwise. Final counts differ exactly on outer rollback
or rollback of a separate inner savepoint. Even equal final counts leave
an observable timing difference.

[Replay](../../verification/metrics/job_enqueue_replay.rb) explicitly
loads the Active Job transaction hook and uses the test adapter with
SQLite. All 32 combinations of deferral, requires_new, inner and outer
ActiveRecord::Rollback and validation outcome matched both queue and
row observations. perform_later reported success inside every scope.
A joined inner rollback alone left the callback registered. Queueing
after commit still permits a failed save when submission is unconditional.

The job takes no arguments. The experiment reads the row after transaction
exit on the writer connection. The fresh worker premise comes from the
separate visibility model. No worker, application configuration, retries,
adapter failures or competing writes are covered. Check these independently
before using the rule for a behavioral diff.

### Adapter failures and a caller retry on false

[EnqueueFailure](../../verification/lean/EnqueueFailure.lean) compares
one unconditional insert and perform_later inside a transaction with
one caller retry on false. Observe truthiness of completed calls, adapter
attempts, accepted count, escaping exception presence and row persistence.
Hold the adapter script fixed. A normal return, even false from the
adapter itself, is classified as ok. ActiveJob::EnqueueError is refused.
An unrelated exception is raised. Acceptance is independent because a
queue can accept a job before the caller learns of failure.

* All five observations agree exactly when the first adapter call returns
  normally. This projection deliberately omits timing and job identity.
* Final counts differ exactly when the first attempt reports refusal
  and the second is accepted. Immediate submission duplicates delivery
  to the adapter's queue if both are accepted in that case.
* Persistence differs exactly when immediate submission encounters an
  escaping exception on an attempted call. A deferred exception occurs
  after commit. Deferred refusal cannot trigger this caller retry.

[Replay](../../verification/metrics/job_failure_replay.rb) checked 72
Active Job and SQLite traces with a scripted adapter. There is no worker,
queue deduplication, transaction retry, callback interference or production
adapter evidence. A caller restarting the entire transaction after an
exception requires a different model.

### Retrying the entire transaction after an adapter exception

[EnqueueFailure.accounting](../../verification/lean/EnqueueFailure.lean)
covers arbitrary finite scripts. Each attempt inserts a new row before
submitting once. Only an escaping adapter exception triggers a retry.
Assume the same adapter outcomes under both schedules, successful DB
operations, sequential execution and queue effects outside SQL rollback.
Deferral preserves attempt, exception and accepted counts and adds one
committed row per escaping exception. Immediate mode commits at most one.
The totals agree exactly when no attempted submission raises.

For an initially absent unique request key, skipping both actions on an
existing row bounds persisted rows by one (keyedBound). A deferred failure
before acceptance can leave one row and no job because the retry skips
submission. An immediate failure after acceptance can leave two jobs
and one row. A database key alone cannot guarantee exactly one job.

[Replay](../../verification/metrics/job_failure_replay.rb) matched 180
unkeyed and 180 keyed traces through four attempts plus the earlier 72
controls. Attempts count adapter calls, excluding retries skipped on a
key hit. Worker execution and concurrent callers remain open. Next compare
an atomic pending record with an independent dispatcher.

### Transactional outbox and indistinguishable restarts

[Outbox](../../verification/lean/Outbox.lean) models one key. The row
and pending intent commit atomically. A sequential dispatcher marks
completion only after external acceptance. For every finite history,
rollback leaves no effects. After commit either intent remains pending
or acceptance has occurred. The exact count includes each acceptance
before the first durable mark plus one for that mark if present.
Recovery requires further progress. The invariant alone gives no deadline.

The ambiguous theorem compares interruption before acceptance with
interruption after acceptance but before recording completion. Both
leave identical durable sender fields. For any finite continuation
selected from those fields alone, accepted counts differ by one.
No such plan can ensure one acceptance in both worlds. This assumes
independent irreversible queue inserts and no receiver feedback.

[SQLite replay](../../verification/metrics/outbox_replay.rb) used separate
application and queue files. Closing the sender connection discarded
uncommitted changes. All 80 commit/rollback histories through three
dispatch attempts matched. Connection closure simulates transaction loss.
No physical crash, concurrent dispatch or worker effect was tested.
Next examine durable receiver deduplication with a stable event key.

### One durable receiver update per event

[Outbox.atomic and bounded](../../verification/lean/Outbox.lean) project
a sequential delivery history onto one stable event key. Initially no
receipt or effect exists. Skip processed keys. If each new receipt and
its business update commit together, the update count is one exactly
when a matching delivery commits, and zero otherwise. Other keys can
interleave. The completed theorem combines sender recovery with this
result under an explicit progress premise from acceptance to a committed
receiver attempt. A durable sender mark alone cannot establish progress.

[Receiver replay](../../verification/metrics/receiver_replay.rb) checked
200 key projections across 100 SQLite histories including connection
closure before commit, split writes and a final retry. Receipt-only
commit followed by retry loses the update. Effect-only commit followed
by retry duplicates it. The 80 sender controls also passed.

Require distinct keys for different logical events, stable identity on
redelivery, durable receipts and one atomic database boundary. External
effects such as email, receipt expiry and concurrent claims are outside
the theorem. Next investigate whether racing database claims refine
the sequential model.

### Interleaved claims on one event

[Outbox.raceBound](../../verification/lean/Outbox.lean) projects a race
onto one key. A worker can claim an unseen key when no other worker
holds it. Only the owner may commit a receipt and one local effect
together, or roll back and release. stepSerial projects each transition
to zero or one sequential deliveries. serialize and bounded give at
most one committed effect for any finite interleaving. An abandoned
claim may prevent progress. Reusing worker identities requires ruling
out stale completions.

[SQLite replay](../../verification/metrics/receiver_claim_replay.rb)
matched ten schedules across two WAL connections, swapping their roles.
The second writer encountered BUSY while the first held its transaction.
After commit a retry inserted nothing. After rollback it could acquire
the key. Without retry both receipt and effect can remain absent.
Use the affected-row count to gate the business update. Treat contention
as distinct from a duplicate. The 200 receiver and 80 sender comparisons
also passed. SQLite serializes writers across keys. PostgreSQL row-level
conflicts, lease expiry and actual worker scheduling remain unverified.

### PostgreSQL conflicts and a fresh retry

[PostgreSQL replay](../../verification/metrics/pg_receiver_replay.rb)
requires pg, initdb and pg_ctl as a non-root user. It creates a private
socket-only cluster. An INSERT ON CONFLICT DO NOTHING RETURNING CTE
feeds the effect insert. PostgreSQL 17.12 matched 40 checks across 16
two-session schedules (32 final key projections and 8 conflict replies).
For equal keys pg_blocking_pids confirmed blocking. For distinct keys
the second statement completed before the first transaction ended.

After rollback the waiter inserted. After commit at READ COMMITTED
it skipped. At REPEATABLE READ it raised a serialization failure and
a fresh retry skipped. The retry assumes no intervening deletion.
[contestedExact](../../verification/lean/Outbox.lean) proves that under
these modeled responses the final update count is one iff either
transaction commits, counting the second after any required retry.
The test checks durable effects only for the selected schedules.
PostgreSQL implementation correctness, retry progress and other
isolation policies remain outside the proof.

### Guarding the effect with an Active Record insert result

[Outbox.guardExact and gatedBound](../../verification/lean/Outbox.lean)
classify three guards for a single-row conflict-skipping insert.
A Result object is truthy even on a duplicate. A nonempty result works
only with a returned row on successful insertion. Checking affected_rows
against one works under an accurate row-count contract. With a correct
guard and atomic commit, even evaluating the guard on every duplicate
refines the sequential receiver and bounds the local effect by one.

[Adapter comparisons](../../verification/metrics/insert_guard.rb) run
through pg_receiver_replay.rb with Active Record 8.1.4.1. SQLite and
PostgreSQL 17.12 agreed on all 24 observations for explicit returning
of id and returning disabled, including conflict. The 40 SQL checks
also passed. The four-root Prism census found seven calls spelled insert
or insert_all. None had an explicit hash as the first insert argument
or a literal one-hash array for insert_all. This screen is syntactic.
It cannot establish receiver class, options, cardinality through locals
or whether the result controls an effect. No application credit follows.
Do not extend the affected-row test to batches without a per-key result.

### Batch claims need key-level evidence

[Outbox.countInsufficient](../../verification/lean/Outbox.lean) rules
out every predictor of whether key 1 won from the input list and total
affected rows alone. Inserting [1,2] with either one already present
gives the same count and opposite answers. Under a single unique key,
no competing writes and successful conflict skipping, wonExactly and
uniqueWins characterize the new keys. returnedOnce proves that every
permutation of those results contains each new key exactly once.

[Adapter replay](../../verification/metrics/insert_guard.rb) checked all
14 nonempty lists of length at most three over two IDs against four
initial key sets on each adapter. SQLite and PostgreSQL 17.12 matched
112 batches including duplicates and mixed conflicts. The prior 64
comparisons passed. Compare sorted keys without dropping duplicate
results. Drive effects from returned IDs, never by zipping with inputs
or repeating an effect for every matching input occurrence.

Returning all inserted keys remains an adapter premise. Multiple unique
constraints, triggers, partial indexes, concurrent changes and conflicting
payloads for the same key require separate treatment. No claim about
input order, payload selection or application coverage follows.

### Reordering a conflict-skipping batch

[Outbox.swapExact](../../verification/lean/Outbox.lean) compares the
stored rows immediately after two adjacent inserts, modulo permutation.
With separate non-null unique indexes on id and alternate, swapping is
safe exactly when the preceding rows already block at least one input,
the two inputs do not conflict, or both full entries are equal.
preserveSuffix extends equality through any common remaining inputs.
The model visits entries in supplied order and skips any conflict.

For (id, alternate) pairs (1,1), (2,1), (1,2) only the first survives.
Swap the first two and two survive. For identical keys with different
payloads the returned IDs can agree while stored values differ. A change
that sorts batches therefore needs evidence about payloads and indexes.

[Active Record replay](../../verification/metrics/insert_guard.rb)
compared full returned and persisted rows for all 125 triples from five
entries on each adapter. All 250 SQLite and PostgreSQL comparisons and
176 prior controls passed. Input processing order is an experimental
premise. No guarantee covers triggers, concurrent writes, nullable keys,
a named conflict target or externally observable ordering.

### Source-pair behavioral diff for adjacent inserts

Run `ruby verification/metrics/batch_diff.rb BEFORE.rb AFTER.rb` on two
single-expression files. The experimental Prism reader accepts a constant
receiver and insert_all with 2–24 literal rows, each containing id,
alternate and payload in that order as unsigned decimal literals of at
most nine digits. Only one adjacent swap is supported. No source executes.

[swapAnywhere](../../verification/lean/Outbox.lean) proves preservation
of stored rows modulo permutation for disjoint keys, for all initial
tables and arbitrary common prefix and suffix. For conflicts the checker
can instead certify a concrete counterexample on the empty table by
deciding the full two executions in Lean. The original prefix limitation
is addressed below. Only universal preservation exits zero. A checker
failure supplies no verdict. Two tests with eleven assertions cover
preservation, changed count, changed payload and refusal cases.

Trust the source projection, standard dispatch, supplied processing
order and the two-index model above. The tool does not inspect schema,
return values, generated columns, triggers, transactions or callbacks.
A positive judgment covers this observation only and grants no merge
authority. No application-level proof or coverage gain is claimed.

### When empty fixtures hide a behavioral change

[shielded](../../verification/lean/Outbox.lean) proves preservation when
an earlier entry uses an id and an alternate from the swapped pair.
Either that entry succeeds or some existing row blocks it. In both
cases at least one contender must be blocked. Otherwise the checker
can construct an initial table blocking earlier contenders on their
other index with fresh keys. Lean checks both uniqueness constraints
and the complete difference for each concrete witness. Construction
is external and witnesses need not be minimal.

Example using (id, alternate) with payload zero throughout. Swapping
the final two rows of [(1,1),(1,2),(2,2)] preserves the empty-table
result. With (1000000000,1) present, (1,1) is skipped and the winner
changes from (1,2) to (2,2). Both SQLite and PostgreSQL reproduced
the difference. Eight new state checks brought the adapter replay to
434 comparisons. Source-pair tests passed 13 assertions. The CLI prints
the witness after checking it. Existence under two indexes does not
establish reachability under application-specific constraints.

### Restricting batch witnesses to a schema dump

Pass an optional third argument to batch_diff.rb for a shared schema.rb.
[BatchSchema](../../verification/metrics/batch_schema.rb) accepts only
the canonical Rails 8.1 single-table shape exercised by the test.
It checks the whole dump alongside Schema.tables because the general
reader intentionally skips indexes and checks. Unsupported schema
returns a separate refusal. Without a dump the result remains model-only.

[validAfter](../../verification/lean/Outbox.lean) proves preservation of
both uniqueness constraints and the modeled nonnegative integer ranges.
The checker validates both input lists and the generated initial table.
The actual Active Record SQLite dump passed. Six mutations covering
uniqueness, nullability, extra checks, extra indexes, table identity and
additional code were rejected. The 13 source-pair assertions passed.

Assume a conventional lowercase plural ending in s, the default primary
key, matching live schema and standard dispatch. The dump check cannot
verify application reachability, custom model mappings, trigger behavior
or schema drift. No multi-table application coverage is claimed.

### Constructing the initial table from empty

[reachable](../../verification/lean/Outbox.lean) characterizes the tables
constructible by direct, in-range inserts from empty. They are precisely
the admissible tables in the two-index model. buildTable inserts the
reversed witness because the model prepends each winner. shortestSetup
bounds growth by the number of input rows. Thus this construction uses
the fewest input rows for that exact table. Another distinguishing table
may be smaller.

The batch diff now prints setup rows in insertion order and checks the
difference starting with that setup applied to empty. The SQLite schema
test materializes a generated two-row fixture through Active Record and
observes different final rows. Three tests passed 25 assertions. Direct
write access is a premise. Application validations, authorized request
paths, generated IDs and callbacks may restrict reachable states.

### Which batch differences survive a restricted setup?

[menuReachable](../../verification/lean/Outbox.lean) characterizes every table reachable
from empty by independently repeatable singleton writes. Both unique indexes must
hold, every row must be in range, and every stored row must occur in the menu.
Rejected writes introduce no new rows. Conversely, inserting the table in reverse
order builds it exactly. This removes an arbitrary initial database from a witness.

[BatchMenu.search](../../verification/metrics/batch_menu.rb) accepts two literal batches
and up to twelve same-owner singleton insert_all expressions. Ruby proposes subsets.
Lean checks the exact returned setup against the menu, bounds and final row difference
modulo permutation. In the [fixture](../../verification/metrics/batch_menu_test.rb)
the two original independent writes yield no witness, while adding (3,1,0)
exposes a difference hidden on empty. A negative search alone remains unverified.
The menu is supplied by the caller. Authorization, guards, transactional grouping,
source extraction, actual schema and runtime dispatch remain external.
No new application or RBS coverage is claimed.

### Can finite checks certify arbitrarily long histories?

Yes for stored rows in this model. `Outbox.menuPreserved` filters the deduplicated
menu to the rows that survived an arbitrary history. Uniqueness makes this
representative a permutation of the actual table. Both batches respect that
permutation by `preserveSuffix`. Lean therefore checks each subset with distinct
keys once, including empty, regardless of history length or write order.

`BatchMenu.search` reports `preserved_from_menu` only after this check succeeds.
The experimental limit is four distinct writes and sixteen total batch rows
because subset enumeration is exponential. Larger unsuccessful searches report
`no_witness_found`. A checker failure raises and supplies no verdict.
A regression deliberately suppresses the Ruby witness and expects Lean to reject
the resulting preservation claim. Adding a permitted write can invalidate an
existing certificate. Recheck whenever either batch, menu or model changes.
This covers neither RETURNING nor intermediate states or other side effects.

### Does preserving stored rows preserve the first returned ID?

[Outbox.firstAcross](../../verification/lean/Outbox.lean) characterizes the
guarantee when each result may independently permute successful inserts.
For the same valid initial table, bounded inputs and equal final rows modulo
permutation, every pair of first IDs (including absence) agrees exactly when
at most one row won. `splitWinners` separates old rows from winners.
`sameWinners` cancels the common initial table and `returningIds` preserves
the ID multiset and length. This applies directly to `menuPreserved` results.

The [adapter replay](../../verification/metrics/insert_guard.rb) swapped two
independent writes with explicit IDs and RETURNING id. Both SQLite and
PostgreSQL changed the first ID on empty and agreed with one or both keys
already present. All sixteen ID lists passed the permutation check within
450 total comparisons. These are controlled observations. Actual order is
not specified by the model. A different first ID is possible, not inevitable.
Require exactly one returned ID per winner, no other writers or trigger
effects, and the same two-index semantics. Recheck if projection, adapter,
schema, inputs or caller change. A caller reading length can reuse the proof.
A caller reading first needs a cardinality bound or a separate ordering proof.
No application coverage change.

### Which insert result does the caller read?

[BatchCaller.compare](../../verification/metrics/batch_caller.rb) accepts direct
constant-receiver literal batches with explicit `returning: [:id]` followed by
`.rows.length`, `.rows.size` or `.rows.first`. It compares matching observation
kinds under the same action menu. The generated theorem uses `returningIds` for
length. For first it combines `menuFirstBound` with `firstAcross`. One representative
per reachable table suffices because permuting the initial rows preserves the
final length and hence the number of winners. A successful first proof covers
the value of a singleton ID row or nil, assuming standard row representation.
It says nothing about array identity. Prism extraction, method lookup, schema
and the adapter contract remain trusted. Recheck after changes to those or
the caller. A storage witness alone does not demonstrate a changed read.

The [fixture](../../verification/metrics/batch_caller_test.rb) certifies length
for swapped independent writes and leaves first unverified. A conflicting
batch with at most one winner certifies first. The static app/lib census found
four insert_all spellings in 516 files (Lobsters 2, CodeTriage 0, Campfire 1,
Writebook 1). None matched the direct read. Three ended a statement list and
one preceded another statement. All four had dynamic inputs. No application
proofs were added. Next trace final values through enclosing contexts before
assuming a standalone call discards its result.

### Does the enclosing expression expose a changed value?

[ResultContext.transport](../../verification/lean/ResultContext.lean) follows
a normally completed expression through statement lists, selected arms and
explicit return. The nearest method or block sees equal values exactly when
the values already agreed or a later statement takes over before return.
[ResultContext.firstAtBoundary](../../verification/lean/ResultContext.lean)
composes this with firstAcross. Under equal storage and unordered successful
IDs, the first ID is stable at that boundary for every result ordering iff
the context drops it or at most one row wins.

Assume the same reached arm and frames, normal completion of the expression
and the same suffix completion on both sides. The suffix may return early.
This excludes changing effects that affect later execution. Recheck on edits
to control flow, dispatch, state dependencies or the consuming block method.
The [Prism scanner](../../verification/metrics/result_context.rb) supplies
frames to Lean. AST extraction, reachability and suffix independence remain
external. A predicate, argument consumer or nonlocal block return stays open.

Across the same 516 files the four insert_all expressions yielded one discarded
value and one conditional block result in Lobsters, none in CodeTriage, and
one implicit method result each in Campfire and Writebook. These are checked
frame classifications only. None establishes an actual first-ID read or a
verified application change. [Fixtures](../../verification/metrics/result_context_test.rb)
show why block results require a second step. Array#each ignores the normal
block value while Array#map collects it. Next follow the method tails through
call sites with dispatch evidence.

### Can a changed association result escape into its caller?

[ResultRelay.relay](../../verification/lean/ResultRelay.lean) combines two
Lookup certificates with ResultContext. Given both successful lookups,
the same reached frames and common suffix completions, the observed values
agree iff the caller discards the method result, the method discards the
inner value, or the selected inner values agree. An early method return
ends at its own boundary. This is a value projection on normal calls.
It does not preserve effects, establish receiver types or prove execution.

In a [Rails 8.1 SQLite fixture](../../verification/metrics/result_relay_test.rb)
a prepended proxy method ran super and returned a symbol. Rows were unchanged.
The old lookup certificate failed, the new one passed, and distinct completion
tags differed only in a forwarding caller. The fixture trusts reflection and
the mapping to tags. Production evidence must bind the receiver, selector,
lookup prefix, visibility and definition revision. Recheck on any change,
including replacement within the same owner.

The [static inventory](../../verification/metrics/result_relay.rb) counted
five matching calls in Campfire (three discarded, one block result and one
method result) and one matching after_create symbol in Writebook. Lobsters
and CodeTriage had no corresponding method tails. These are lexical matches
only. No application dispatch was certified. Next separate ordinary callback
results from callback termination and transaction effects.

### When can an after_create completion change durable writes?

[CreateCompletion](../../verification/lean/CreateCompletion.lean) compares
save! replies and persistence of a new row plus one callback write. Both
writes run before the callback finishes. Assume an ordinary joinable outer
transaction commits, with exceptions rescued outside any inner savepoint
but inside the outer transaction. No additional handlers, callback effects
or database failures are modeled.

| after_create exit | save! observation | standalone | joined | requires_new around save! | also roll back on nil |
| --- | --- | --- | --- | --- | --- |
| true, false, nil | true | kept | kept | kept | kept |
| ActiveRecord::Rollback | nil | undone | kept | kept | undone |
| throw :abort | UncaughtThrowError | undone | kept | undone | undone |
| ArgumentError | ArgumentError | undone | kept | undone | undone |

`ignoresValue` erases normal return tags. `differs` characterizes every
difference from standalone in this model. A joined save! can consume
ActiveRecord::Rollback before the enclosing savepoint sees it. `restore`
proves that raising Rollback in the enclosing requires_new block on a nil
reply recovers standalone observations for these exits. This is a scoped
comparison, not general rewrite permission.

The [fixture](../../verification/metrics/create_completion.rb) uses a marker
written before the savepoint to check that unrelated outer work survives.
ActiveRecord 8.1.4.1 on SQLite and PostgreSQL 17.12 matched all 48 cases
within 498 replay comparisons. This tests Rails correspondence empirically.
It does not establish dispatch for any application, object state after undo,
sequence values, or after_commit behavior. Generate should require a normal
completion premise before assuming a successful save! returns true. Next
vary rescue placement and outer completion.

### Does moving a rescue preserve save! behavior?

[CreateCompletion.relocation](../../verification/lean/CreateCompletion.lean)
compares three rescue positions around a requires_new block nested in a
joinable outer transaction. The handler records the exception kind and
finishes normally. For distinct positions the reply tag and both groups of
rows agree iff no exception escapes save! in this model.

| Handler for ArgumentError or uncaught abort | Prior work | Record and callback write |
| --- | --- | --- |
| Inside savepoint | kept | kept |
| Between boundaries | kept | undone |
| Outside outer transaction | undone | undone |

A swallowed ActiveRecord::Rollback produces nil and keeps both groups here.
No explicit nil guard is present. Assume the exception occurs after both
writes, no other handlers, no SQL failures and normal outer completion if
reached. Recheck on edits to transaction nesting, exception classes or
recovery code. SQLite and PostgreSQL matched 36 additional cases, bringing
the controlled replay to 534 checks. No public application was executed.

[CreateCompletionRBS](../../verification/metrics/create_completion_rbs.rb)
parses the shipped model contract and seven checked-in top-level Shop file
declarations, including Labelled::_Shared. For the two candidate return
types true and true?, nullableExact shows only true? covers all modeled
normal replies. All eight passed. Narrowing Order#save! to true in a temporary
copy failed Lean checking. This supports the existing nullable declaration.
It does not prove extraction, full contract applicability, every Rails
completion or persistence from the reply. Next inspect whether a surviving
row and the in-memory record can diverge after rollback.

### Does a clean object imply that retrying save! writes its current value?

[RollbackObject](../../verification/lean/RollbackObject.lean) distinguishes the
SQL value from the dirty baseline and current attribute. It reuses SaveBoundary.save
for the successful write. In the partial-write model, retryMismatch holds exactly
when the write rolled back without restoring the baseline, the previous SQL
value differed from the attempted write, and the current value still equals
that write. The object then reports clean even though SQL differs.

The [replay](../../verification/metrics/rollback_object.rb) uses ActiveRecord
8.1.4.1, one non-null integer without a default, generated IDs, no callbacks
or concurrent changes, and a joinable outer transaction. It checks new and
existing records, standalone saves, nested saves and a second save of the
same instance inside a savepoint after an outer save. For the latter shape
only, the model predicts no baseline restoration on inner rollback. Rails
uses transaction state depth in restore_transaction_record_state. This
mapping is empirical and must be revisited on version or wrapper changes.

SQLite and PostgreSQL 17.12 each matched 48 cases including ID and persisted?
checks in Ruby and three Lean checks per case (822 combined replay comparisons
including earlier suites). In two cases per adapter the outer value was 4,
the inner write was 2 and the current value was 2. After inner rollback
and outer commit, marker_in_database reported 2. Retrying save! left 4
in SQL. Counts describe a constructed grid, not application incidence.

Do not infer database equality from a clean dirty tracker. The theorem is
conditional on the restoration decision and on partial writes. ID lifecycle
is not proved. A separate SQLite probe with update! in a savepoint left a
fresh instance reporting persisted? after its row disappeared. Next model
wrapper depth and generated identity before extending this result to update!.

### Can update! replace assignment followed by save! on a fresh record?

[RollbackObject.replaceSave](../../verification/lean/RollbackObject.lean)
compares row presence, persisted?, ID presence and row presence after retry.
The projection differs exactly on a rolled-back non-full boundary in this
model. The scalar retry proof above requires a row or an insert path.
`agreesWhenPresent` makes this premise explicit. An UPDATE of a missing row
cannot recreate it, even if a subsequent attribute edit makes it dirty.

ActiveRecord 8.1.4.1 Persistence#update! wraps assignment and save! in
with_transaction_returning_status. Transactions#save! also enters that
wrapper. Each entry increments the remembered record level. During rollback
restore_transaction_record_state checks force_restore_state or level at
most one. This level counts remembered state entries, not SQL nesting.
The [fixture](../../verification/metrics/rollback_object.rb) observes those
arguments before calling super and checks the predicted levels (1 and 2).
The mapping from Rails source to this rule is empirical.

On SQLite and PostgreSQL 17.12 each, 16 cases crossed wrapper, full versus
savepoint boundary, commit versus rollback and a later edit. In the two
update! savepoint rollback cases per adapter, the fresh record retained its
generated ID and reported persisted? with no row. Retrying save! returned
true without inserting a row in both cases. The full replay passed 934
comparisons. These are synthetic cases, not counts of affected applications.

Assume a single fresh record, a successful initial write, no prior enrollment,
a generated key, no key reuse by another writer, no optimistic locking or
extra hooks, and a committing outer transaction around the savepoint.
Recheck after wrapper or transaction changes. Neither persisted? nor a true
save! reply proves row existence. Next inspect whether subsequent reads
require a reload or a separate identity check.

### Does a successful reload establish insertion identity?

[RollbackObject.retainedKey](../../verification/lean/RollbackObject.lean)
specializes the fresh update! savepoint case. At that fixed key, a later
read may encounter the original insertion, no row or a replacement.
`insufficient` shows that even a positive earlier existence result and the
reloaded marker cannot distinguish two insertions with equal payload.
`checkThenReload` isolates the required condition at the second snapshot.
`guardedExact` proves that filtering by the original generation in the same
read returns precisely the matching version in the model.

The [replay](../../verification/metrics/rollback_object.rb) crossed commit and
rollback with no change, deletion and explicit key reuse with equal or
different markers. Both SQLite and PostgreSQL 17.12 matched the 48 added
checks (982 overall). A missing row raised RecordNotFound without clearing
persisted? on the retained instance. With reuse, reload returned that same
Ruby object populated from the replacement. The original generation filter
rejected both replacements. The fixture explicitly supplies reused IDs.
It does not measure automatic sequence reuse or concurrent schedules.

Assume an unscoped single-key read, a captured original token that is immutable
and never reused for that key, and no changes between the fixture's comparison
reads. The synthetic generation column does not establish those invariants in
an application. A separate exists? cannot guarantee a subsequent read.
Nor does a successful guarded read protect a later write. Next check whether
a single conditional update preserves replacement rows under the same premise.

### What changes when an UPDATE also checks insertion identity?

[RollbackObject.writeDiff and storageDiff](../../verification/lean/RollbackObject.lean)
compare an ID-only update with a generation predicate in the same statement.
At one fixed key, the count and stored row together differ exactly when a
different generation is present. Storage alone differs only if its marker
also differs from the assigned value. For example, writing 2 over 2 can
return one versus zero with identical stored data. A missing row matches
neither query. A concurrent edit of the same insertion still matches both.

[ActiveRecord replay](../../verification/metrics/rollback_object.rb) checked
48 cases across SQLite and PostgreSQL after a positive existence check.
[Two PostgreSQL connections](../../verification/metrics/pg_receiver_replay.rb)
checked 12 more READ COMMITTED schedules, including eight observed waits.
When delete and reinsert committed before the UPDATE snapshot, only the
ID-only query matched the replacement. Commit during the wait produced zero
matches for both. Rollback let both match the original. The combined replay
passed 1,042 checks.

`scheduledDiff` proves the difference criterion under this modeled visibility
rule. PostgreSQL correspondence remains experimental. Assume a unique key,
a captured immutable generation never reused for that key, non-null values,
ordinary matched-row counts and no triggers or additional effects. No
equivalence claim covers callbacks or application behavior. Recheck on
changes to predicates, isolation, key semantics or result consumers.
Next separate protection against replacement from detecting intervening
edits to the same insertion.

### Does optimistic locking detect every intervening write?

[RevisionGuard](../../verification/lean/RevisionGuard.lean) tracks an insertion
generation and a lock revision at a fixed key. A tracked write increments
the revision even for an unchanged value. Replacement advances the generation
and resets the revision. A silent write changes only the marker.
`exactGuard` proves that comparing both tokens succeeds exactly when every
intervening event was silent (including an empty history). `trackedExact`
reduces this to no intervening events if all writers participate.
`markerDiff` characterizes the difference from comparing the marker alone
on tracked histories. A nonempty history ending at the original marker
distinguishes the two, including an edit followed by a reversal.

The [ActiveRecord replay](../../verification/metrics/revision_guard.rb)
enumerates 43 histories of length zero through two on each adapter. It checks
ID-only, marker, revision and combined update_all predicates plus update!
on the original instance. An affected count of one and a successful update!
both project to acceptance. StaleObjectError projects to rejection. These
APIs still differ in exception behavior. Each comparison also checks the
final generation, marker and revision via a fresh find. Reusing first! on a
previously queried relation produced stale observations in the initial probe.

ActiveRecord 8.1.4.1 hash update_all incremented lock_version. The tested
update_columns did not. Revision alone missed replacement with a reset
revision. SQLite and PostgreSQL matched 430 new comparisons (1,472 combined).
Assume single-row atomic writes, no overflow, no extra callbacks or triggers,
monotone generation labels and no missing row at the final write. These are
controlled sequential histories. No literal lock_version column was found in
the four baseline schema.rb files. Custom locking and live schema are unknown.
Next distinguish a cached relation read from a new database observation.

### Does an unchanged enum wrapper suffice for dependent scopes?

No. [The independent replay](../../verification/metrics/enum_dispatch_replay.rb)
uses ActiveRecord 8.1.4.1 and SQLite. A positive enum scope calls where
on the executing relation. A model singleton where override alone left the
control relational. A default scope extending the relation with a where
returning String made the dependent visible scope return String. With
both recorders enabled, model reflection fed through Shop facts and
Signatures.of emitted untyped with the experiment off and a relation union
with it on at 5712175d. The grouped-relation warning did not prevent this.
A fresh wrapper check did reject a later model override.

Run ruby -Ilib /absolute/path/to/enum_dispatch_replay.rb from the target
checkout. Use --reproduce only for the historical mismatch. The ordinary
mode requires conservative output and also passes on a baseline lacking
the experiment, so verify the enabled positive control separately.

[ScopeDispatch.knownDispatch](../../verification/lean/ScopeDispatch.lean)
lifts PartialLookup.exactWinner over nonempty sets of nonempty paths.
Require every relevant send on every reachable receiver, including scope
construction, current scope, dependency selectors and relation where.
A missing slot before a winner blocks reuse. A hole after it is harmless
for that lookup alone. Invalidate dependent results on changes to effective
definitions, extension order, receiver sets or scope construction. Reject
unknown contexts. The theorem assumes path coverage and faithful chains.
It does not certify Ruby extraction, method contracts or the experiment.

### Does loading a relation refresh first!?

[RelationFirst](../../verification/lean/RelationFirst.lean) models the second
first! on one ordered relation. Rails 8.1.4.1 find_nth memoizes a successful
offset lookup with ||=. A miss on an unloaded relation can query again.
A loaded empty collection can answer the same miss without SQL. The offset
entry can survive load even when load fetches fresh records. Reset clears
both caches. Reload resets and loads.

The stale theorem compares one non-null marker (absence means RecordNotFound)
with the current database snapshot. Reuse or load differs exactly when the
relation was loaded or the first lookup succeeded, and the retained marker
or absence differs from SQL. Alias separately tracks Ruby identity. Equal
markers do not imply identical objects. A local unsaved edit can be visible
through an alias. A SELECT alone cannot establish freshness.

[Controlled replay](../../verification/metrics/relation_first.rb) disabled
the SQL query cache and checked value, SELECT count and object identity.
On each of SQLite and PostgreSQL 17.12, 24 of 72 constructed cases differed
from SQL, including five with a SELECT. Eight extra cases per adapter checked
a third read (1,632 comparisons in the combined replay). These are test
grid counts. The model assumes synchronous standard lookup, at most one
row, no callbacks, no changes during an individual observation and external
writes through a separate relation. Extraction and Rails correspondence
remain empirical.

Reset then first! and reload then first! agree on these immediate observations.
They differ in loaded state. Under a subsequent database change, thirdDiff
proves the next marker or exception differs exactly after a miss followed
by an insert. Preserve the distinction for Behavioral Diff. Next test which
writes invalidate the offset memo on the original receiver versus a copy.

### Can equal SQL substitute for receiver identity after writes?

No. [RelationFirst.summarize](../../verification/lean/RelationFirst.lean)
reduces any finite list of completed writes between first! observations to
whether one of them cleared the reader. In this model update_all, delete_all
and insert_all clear their receiver. Relation#create! leaves the memo intact.
There are no intervening reads or explicit resets. Receiver tokens represent
object identity. The final SQL marker is supplied independently.

For an identical final database observation, receiverDiff characterizes
when replacing the writer by a distinct relation changes the combined
marker, SELECT count or instance reuse. The operation must clear the
receiver and the reader must already be loaded or have a successful memo.
staleAfter isolates marker differences alone. createInsertMiss shows that
after an initial miss followed by a successful insertion, a same-receiver
create! can leave first! raising while insert_all lets it succeed exactly
when the reader was loaded. This compares only the subsequent read under
equal final rows. It does not equate callbacks or write return types.

[Adapter replay](../../verification/metrics/relation_first.rb) checked
an alias, dup and a fresh relation with equal to_sql, both load states,
an initial hit or miss and four operations. SQLite and PostgreSQL passed
96 added checks (1,728 combined). Assume standard synchronous ActiveRecord
8.1.4.1, ordered reads, no query cache, callbacks or overrides, successful
writes and no implicit reads by user code. Rails reset behavior is an
empirical premise. Recheck when aliases, methods or framework versions
change. Next separate successful invalidation from exceptional write exits.

### Can an undone write still change first!?

Yes. [RelationFirst.failureDiff, undoStale and undoMiss](../../verification/lean/RelationFirst.lean)
separate statement failure before receiver reset from successful bulk SQL
followed by transaction rollback. Both paths leave the same SQL rows.
When the initial relation was loaded or held a successful offset lookup,
the paths differ in at least one subsequent observation (marker or absence,
SELECT count, reuse of the last observed instance). A successful reset
without another read forces a fresh lookup. A failed statement can retain
an unsaved local edit on the original instance.

An intervening read changes the conclusion. A successful first! before
rollback can retain the transient row even after an insert is undone.
A miss on an unloaded relation is retried. Loading an empty result after
a delete can instead leave first! raising RecordNotFound after rollback
restores the row. These are reasons to track the order of reads and writes
when checking an edit that moves a query across a transaction boundary.

[Replay](../../verification/metrics/relation_first.rb) added 22 cases per
adapter with loaded and unloaded readers, insert_all, update_all and
delete_all. Insert and update failures used a NOT NULL constraint and
rescue outside the transaction. SQLite and PostgreSQL matched all 44
added cases within 1,772 comparisons. No failure case for delete was
tested. Assume the same receiver, an ordinary synchronous single-row
query, query cache disabled, no concurrent changes or callback resets.
The position of reset and survival of relation-local state remain Rails
assumptions. Next check whether explicit reset after rollback suffices
when callers also retain a separate reference to the returned object.

### Which callers distinguish relation reset from record reload?

[RelationFirst.exactDiff and safeReads](../../verification/lean/RelationFirst.lean)
classify a finite list of caller observations. A caller retains the instance
read during a write that later rolls back. Compare relation.reset.first!
with retained.reload, rescuing RecordNotFound in both paths. All selected
observations agree iff the filtered list of differences is empty.

| Observation | When it differs |
| --- | --- |
| Immediate marker or missing result | Never |
| Marker on the retained variable | Restored row has a different marker |
| Next first! marker or absence | Row is absent, failed instance reload left a cached hit |
| Same model and ID via == | Never |
| Ruby identity via equal? | Row is present |

Run `ruby verification/metrics/reload_diff.rb 2 1` for a restored marker
or replace 1 with missing for an undone insert. Append a subset such as
`immediate nextRead` to restrict the report. Lean checks both lists before
printing. The tool takes caller observations as input. It does not establish
that they cover all uses or compare SQL counts and exception details.

The [adapter replay](../../verification/metrics/relation_first.rb) passed
36 new checks (1,808 combined) on SQLite and PostgreSQL, including relation
reload as an immediate alternative to reset followed by first!. Assume one
fixed key, no intervening writes, no key reuse, normal model equality,
standard instance reload and no other cache resets. A missing row and an
existing row with a null marker are not interchangeable. The fixture uses
non-null markers. Next extract observed uses from a restricted Ruby caller.

### Can the caller supply its own observation list?

[ReloadSource.compare](../../verification/metrics/reload_source.rb) takes
two Ruby methods. Prism must match the entire restricted template with
the same ordered array of one to 32 scalar reads. Only the refresh expression
changes. Unrecognized uses, leaks, extra statements and different rescue
clauses stay unverified. The CLI never executes either input.

[RelationFirst.classifyAll and callerEquivalent](../../verification/lean/RelationFirst.lean)
reduce all natural-number markers to three cases. Absence, the same marker
and a different marker suffice to decide equality of the returned projections.
Lean checks both partitions and a universal return equality or its negation.
A changed verdict means at least one modeled input distinguishes the methods.
The parser, mapping from expression to projection, stable dispatch and
retained-record premises remain trusted. Neither SQL count nor changes to
objects observed outside this method are covered.

Run `ruby verification/metrics/reload_source_replay.rb` to extract the two
[fixed fixture methods](../../verification/metrics/reload_source_replay.rb)
and compare all five projections with actual SQLite execution. The three
cases matched. The [tests](../../verification/metrics/reload_source_test.rb)
also cover a preserved two-read return and eight rejected inputs. No real
application coverage is claimed. Next trace aliases beyond the return array.

### Can an unchanged method return hide a caller-visible change?

Yes. [RelationFirst.boundaryExact and aliasOnly](../../verification/lean/RelationFirst.lean)
compose the return projections with later reads through two aliases.
When the method arrays agree, the caller pair differs exactly when at
least one external observation is in the difference set. This assumes
stable state and read-only projections between observations.

[ReloadAlias.compare](../../verification/metrics/reload_alias.rb) checks two
view definitions and one unchanged caller. The caller assigns record and
relation aliases before calling view and returns the answer together with
an array of marker reads. The entire caller must match. Passing an alias
to another method or duplicating the relation stays unverified. The
[SQLite fixture](../../verification/metrics/reload_alias_test.rb) parses
and executes the same fixed methods. The immediate marker agreed in every
case. After rollback of an insert the later relation read differed.
Restoring a different marker changed the retained record read. No difference
appeared with equal markers or with the external reads removed.

This certifies the modeled return pair only. The caller must dispatch to
the supplied view, held must be the instance memoized by scope, and reads
must use the assumed Rails implementations. Prism translation and those
bindings remain external. Next connect lookup evidence to this call edge.

### Can state restoration be excluded from initializer entry analysis?

[RestoreEntry](../../verification/lean/RestoreEntry.lean) separates the
argument tags entering one resolved parameter from values reaching one
field. For arbitrary candidate predicates, excludeExact permits ignoring
a supplemental trace iff its entry tags are covered by the visible tags.
Without any information about visible tags, bypassOnly requires zero
entries. For a specific candidate type, combined uses NewBinding.covers
and requires that all additional entries satisfy that type. independent
shows that the argument guarantee need not hold for restored fields.

The [Ruby replay](../../verification/metrics/restore_entry.rb) uses only
local round trips and TracePoint. After an Integer construction and a
String assignment, plain Marshal restoration copied a String with zero
initializer entries. A marshal_load hook and a load callback each entered
the tracked initializer with a String. A later constructor consuming the
restored field did too, despite zero entries during load. Eight projection
checks passed. The trace groups field observations after argument events
and makes no temporal claim. This is not a proof of Ruby hook coverage.

Keep Assigned::Code#built_by_new? for field reasoning. A separate parameter
check needs resolved loader dispatch, a complete reachable class and hook
inventory including nested objects, callback and indirect call coverage,
and sound argument values at later sites independent of the proposed field
type. Unknown effects, mixin changes, selector forwarding and reflective
entry remain blockers. Invalidate on changes to those dependencies. No
parameter gain follows from counting blocked slots. Next seek a verifiable
closed subset of loader effects.

### Which view definition supplies the caller result?

[ReloadDispatch.linked](../../verification/lean/ReloadDispatch.lean) composes
PartialLookup.sound and boundaryExact. Given the two reviewed winners, all
concrete chains fitting their partial snapshots yield the same conditional
difference criterion. Missing slots after the winner do not matter for this
send. Missing slots before it prevent certification.

[ReloadAlias.checked](../../verification/metrics/reload_alias.rb) additionally
requires reviewed unbound methods for observe and view and frozen source from
the same trusted boot. It checks current public method identity, unique view
owner and preceding lookup slots, then asks Lean to check the return verdict
with those snapshots. The source-only compare API still assumes dispatch.
[Tests](../../verification/metrics/reload_alias_test.rb) reject a prepended
override, a missing pin and a singleton caller replacement. The link does
not verify the association of boot methods with source bytes, reflection,
lexical refinements, later mutation, argument aliasing or Rails internals.
Recapture after changes to those premises. The synthetic replay establishes
no application coverage.

### Can nested restoration bypass constructor argument inference?

[RestoreEntry.closedExact](../../verification/lean/RestoreEntry.lean)
proves that a tree is closed iff every modeled run supplies zero constructor
entries. A plain leaf restores data directly. A pair concatenates traces.
An unknown subtree admits any trace, including an initializer call, so
one nested unknown defeats this universal guarantee. This is exact for
the abstract runs. Refusal does not imply an actual call.

[Replay](../../verification/metrics/restore_tree.rb) checks 11 synthetic
Psych input classifications in Lean. The candidate subset uses bounded
ASCII documents with quoted leaves and simple collections. Nested tags,
aliases, merge keys and implicit dates are examples of refusals.
The Ruby extraction is experimental. Applying the theorem requires
pinning the exact bytes, parser and dispatch, excluding callbacks, custom
handlers, path effects and overrides, and justifying the plain leaf and
collection traces. Changes to any of these invalidate reuse. Restored
fields and later consumers need separate evidence.

Passing four checkout roots to the replay scanned 139 Lobsters, 70
CodeTriage, 190 Campfire and 117 Writebook Ruby files under app and lib.
The direct constant spelling filter found one matching loader call,
with a local path argument and no pinned bytes. No site was discharged.
Aliases and dynamic sends are outside this inventory. Keep the constructor
guard in place. No generated RBS or slot gain was measured.

### When can an instance fact survive a receiver change?

[ReceiverTransfer](../../verification/lean/ReceiverTransfer.lean) models
possible normal receiver transitions. The key includes both object identity
and a dependency revision. The theorem `exact` characterizes preservation
of **every** key predicate by equal keys. An alias with unchanged dependencies
qualifies. A fresh instance or a reload needs more evidence. For a particular
fact, `compose` chains independently checked steps. For all universal
properties of one observation, `transfer` requires exactly inclusion of
the new outcome set in the old one. This is one-way refinement. Check both
directions for equal sets. With total observations, `nonempty` also
preserves a unique outcome. Include lookup failure explicitly.

In a synthetic ActionDispatch experiment a named path was present on a
drawn route set and absent on a fresh instance of its class. In a Shop
writer experiment with a plain RouteSet class, an injected application
contract and experimental generated route signatures, Steep 2.1 inferred
String both directly and through `routes.class.new`. The latter therefore
lacks lookup evidence. This does not refute a conditional normal return
type. Restrict helper evidence to the observed receiver and invalidate it
on dispatch or route changes. Test fresh construction separately.

The four theorems require no axioms. They do not establish key extraction,
transition coverage, observation completeness, Rails dispatch or a mapping
from Steep types. No target or coverage gain is claimed. Next check
whether emitted types prevent transfer through inherited constructors.

### Can RBS limit route evidence to the original receiver?

[Steep replay](../../verification/metrics/receiver_rbs.rb) tests four
orderings of two intersections on a reduced fixture. Use
`App & _BootApp` for the application and `Routes & _BootRoutes` for its
routes. With these base declarations Steep 2.1 reports String at an Integer
sink for both the direct path and a local alias. It reports missing helper
lookup on five paths through construction or copying. The three option
and block controls produce no diagnostic, which cannot establish a type.
Reversing either intersection loses both positive results. The same
preferred order worked in a separate experiment adapting writer fragments
with an injected application contract.

This is an implementation observation. The order dependence prevents
treating the intersection alone as a semantic guarantee. Copying may
retain capabilities at runtime, so a missing helper diagnostic can be a
false finding. Before adopting the encoding, check inherited overloads,
copies and actual generated signatures again after declaration or checker
changes. ReceiverTransfer still requires dispatch and revision evidence.
No application coverage or production change follows from this replay.

### What must a reusable lookup key distinguish?

[ReceiverTransfer.keyExact](../../verification/lean/ReceiverTransfer.lean)
characterizes reuse of every universal observation guarantee in both
directions. States with equal keys must have identical possible outcomes.
For a single guarantee or one direction this can be stronger than needed.
`copyLookup` suffices when resolution factors through a shared table,
its revision and dispatch evidence. This factorization is a premise.
Include receiver identity when methods depend on additional local state.

[Local replay](../../verification/metrics/receiver_key.rb) on Action Pack
8.1.4.1 found that both copies shared the named route table and exposed
the helper. After a singleton override on the original, a new clone kept
the override and a new dup lost it. A lexical refinement also changed
Array join on the same object from String to Integer. Consequently,
invalidate on changed singleton lookup or lexical context even with
identical data. The earlier intersection experiment can flag valid copies.

The join normal-return contract remains conditional. A separate synthetic
experiment with reflective method definition bypassed a syntactic selector
filter. Require evidence of the actual target before using that contract.
Next connect revision changes to dependency extraction and decline reuse
when lookup is unknown. No completeness of Ruby extraction, runtime
coverage or generated method gain is implied.

### When can incomplete lookup evidence be reused?

[ReceiverTransfer.reuseExact](../../verification/lean/ReceiverTransfer.lean)
rejects missing evidence on either side, including two missing keys.
Bidirectional reuse of all universal observation guarantees is sound iff
states in each populated bucket agree on possible outcomes. Unknown states
need no agreement. Five Lean guards cover presence and equality.

The [Prism experiment](../../verification/metrics/lookup_invalidation.rb)
compares keys from two snapshots. It pins exact ordered source entries,
selectors and an external revision. Even a clean edit invalidates the key.
A syntax error, refinement, reflective replacement or other recognized
hazard can also prevent key construction. The [tests](../../verification/metrics/lookup_invalidation_test.rb)
include reflective join replacement and mutation of the input buffer.
Only compare keys produced by this builder. Key extraction, Ruby equality,
complete dependency inputs and the revision's coverage of runtime state
remain trusted. A clean scan alone cannot establish dispatch.

With app and lib roots, the compact_blank/reject/join filter found no
listed hazard in 99/139 Lobsters, 61/70 CodeTriage, 137/190 Campfire
and 63/117 Writebook files. For image_tag/tag only the first count changed
to 100/139. Ancestor operations alone flagged 154/516 files. These are
file counts with overlapping reasons, not verified calls or proof reuse.
A whole-application veto would reject every checkout. Next isolate the
lookup dependencies of each receiver while retaining a fallback for
unknown effects. No application inference rule changed.

### Which lookup changes preserve the selected definition?

[LookupPair.exactPair](../../verification/lean/LookupPair.lean) connects
PartialLookup.exactWinner to ReceiverTransfer.reuse. The test accepts
exactly when every pair of independent completions of the two search
paths resolves to the same successful definition. Path lengths may differ.
A hole before selection prevents reuse. A hole after selection does not.
Shared constraints between unknowns could justify additional cases.

[Replay](../../verification/metrics/lookup_pair.rb) compared six synthetic
Ruby revisions with the original and checked four additional path controls.
Changing a shadowed body, including an empty module and removing the
intervening overrides kept or restored selection. Defining the selector in
that module or the child, or replacing the winner in its original owner,
prevented reuse. IDs are fixture supplied and must distinguish revisions.
The extractor must independently establish precedence, absence, visibility,
lexical context and identity across snapshots. No app reuse rate follows.

The same wrapper method returned 2 then 4 after replacing its super target.
Reuse only the initial selection evidence. Recheck downstream dependencies
including super from its exact occurrence before transferring return or
behavior evidence. Next connect these checks on repeated owners.

### Which unknown ancestors matter to super?

[PartialSuper.checkExact](../../verification/lean/PartialSuper.lean)
combines the existing partial lookup model, occurrence-based super path
and optional reuse gate. Replace every hole with a blocked slot. This is
one legal completion. If that path succeeds, it cannot have visited a
hole, so every completion gives the same trace. Thus two snapshots pass
exactly when all completions share one successful definition sequence.
Repeated definitions retain multiplicity. Moving an empty slot can
preserve the sequence. Dropping a repeated wrapper can change it even
when initial selection agrees.

[Replay](../../verification/metrics/partial_super.rb) compared four Ruby
traces, all 16 ordered pairs and three partial controls. With an included
and prepended wrapper, the trace visited that body twice. Defining a
terminal method in between cut off the second visit. A hole after the
last required body allowed reuse, while either intervening hole did not.

The model assumes supplied precedence, accurate definition versions and
a fixed decision for each body to continue once or stop. Unknown slots
admit arbitrary completions including blockers. Conditional super,
multiple calls, exceptions, argument effects and lookup mutation need
additional evidence. This does not certify equal results or application
coverage. Next investigate input-dependent continuation decisions.

### Which callers observe a conditional super change?

[GuardedSuper.exactDiff](../../verification/lean/GuardedSuper.lean)
lifts the pure SuperResult evaluator to two partially known lookup paths.
For a chosen observation of the return value, a definite change or
preservation verdict holds iff every independent completion produces
that verdict. A reached hole admits a blocker, so no verdict is available.
An earlier truthy fallback can skip that hole and retain a verdict.

For `x || super`, changing a terminal parent from one string to another
changes the returned value exactly for nil and false. A caller branching
only on Ruby truthiness takes the same branch for every modeled value.
This is the all-input theorem `changedInputs`. The [Ruby replay](../../verification/metrics/guarded_super.rb)
checked 16 comparisons on eight inputs including zero and the empty string,
plus eight controls with missing parent evidence.

The model treats x as a stable environment read. Require unchanged
forwarding, trusted lookup slots and pure terminal, delegation or fallback
bodies. The generic observer is a mathematical function. Ruby equality
overrides, identity, effects, exceptions and caller behavior beyond that
observation remain outside the claim. No automatic source extraction or
application gain follows. Next bind these premises to source evidence.

### Which source fragments qualify for the argument fallback?

[GuardedSource](../../verification/metrics/guarded_source.rb) accepts one
unchanged ordinary instance definition reading its sole required argument
on the left of an OR and forwarding with bare super on the right. Both
supplied parents must have the same selector, one required argument and a
single short lowercase ASCII string literal. The leading byte in the numeric
encoding distinguishes the empty string. The [replay](../../verification/metrics/guarded_source_test.rb)
checks two pairs and 13 refusals including reassignment, explicit argument
lists, blocks, optional parameters and interpolation.

GuardedSuper.lowerCorrect and sourceDiff cover the normalized model for
all inputs and text IDs. The value changes exactly for falsey inputs and
unequal IDs. Truthiness stays fixed. Prism extraction, encoding, parent
selection and unchanged argument forwarding remain external. Recheck on
any source or dispatch change. This does not model string object identity.

Across 516 tracked app and lib files with no parse failures the instance
super inventory found 16/8/16/8 definitions in Lobsters, CodeTriage,
Campfire and Writebook. Zero matched the argument fallback. A sequence
ending in bare super occurred in 3/4/1/1 definitions. These nine are
candidates for prefix analysis, with no inferred slot or proof credit.
Check for changed argument bindings, early exits and dispatch effects first.

### Can a literal write before super affect the parent result?

[SuperPrefixFrame.exactReads](../../verification/lean/SuperPrefixFrame.lean)
compares distinct literal writes to one field before forwarding one
positional argument. Given a successful original pessimistic evaluation,
every completion preserves the parent's value and read sequence iff
the original trace skipped the field. A string is truthy, so a read of
that field in the pure fallback model determines the result. This does
not generalize to arbitrary Ruby reads whose values may be discarded.
The store preserves the argument and supplied lookup suffix by construction.
A frozen receiver blocks entry. The changed field remains observable even
when the parent result agrees.

[Replay](../../verification/metrics/super_prefix_frame_test.rb) checked
nil, false, zero and empty string with a parent returning the argument
or falling back to the field. Only the first two results changed.
A frozen receiver raised before the parent. The model does not establish
parent purity, argument binding, receiver mutability, absence of callbacks,
concurrent effects or actual dispatch from source.

[Inventory](../../verification/metrics/super_prefix_frame.rb) classified
nine tails across 516 tracked files with zero parse failures. Six had
branches, one had indexed updates, one matched the literal store shape
and one had another prefix. Counts use the classifier's priority order.
No parent was certified from application source. Next classify branch
exits and condition effects before extending the forwarding rule.

### When does a branch hide a parent change?

[SuperReach](../../verification/lean/SuperReach.lean) checks two
prefixes given predicate outcomes. In `return false if a || b` the
tail is reached exactly when both tests return falsey values. The second
outcome is needed only after a falsey first test and describes that
post-test state. In `raise unless a` a truthy result reaches the tail.
A falsey result needs independent evidence that the raise expression
actually raises. Otherwise the checker abstains.

For an unchanged prefix decision, `masked` characterizes a definite
unchanged outcome. Early false and known exceptions hide even an unknown
parent. Entering the tail requires two known matching parent outcomes.
An unknown decision never establishes preservation. This observation
distinguishes a raised exit from a return but ignores exception details,
effects and identity. Revalidate predicates, dispatch, forwarding and
prefix stability before reuse.

[Replay](../../verification/metrics/super_reach_test.rb) checked 30 Ruby
cases with nil, false, zero, empty strings and exceptions, plus missing
evidence controls. Overriding raise to return normally reached the parent.
[Inventory](../../verification/metrics/super_reach.rb) found one early
false OR, one raise send, two formal writes and two other prefixes in
the six branched tails across 516 files. These are syntax counts. No
concrete application input or predicate outcome was established.
Next inspect the two rebinding cases for changes to forwarded values.

### Which binding reaches bare super after reassignment?

[Rebind](../../verification/experiments/method_ast/Rebind.lean) reuses
Defaults.bindArgs and Constructor tags. For one positional or named slot,
requiredSafe characterizes parent acceptance by the last executed write,
or the original binding when there are no writes. For an optional slot
with an independently skippable assignment, exactCheck requires inclusion
of the supplied tags, default and replacement tags. This is exact for
that independent abstraction. Correlated branches can admit tighter types.
parentSafe connects it to a single required parent slot.

[Replay](../../verification/metrics/super_rebind.rb) passed 50 Ruby
comparisons including explicit nil versus omission, three ordered write
cases, three Ruby-only two-keyword controls and three contract checks.
The two formal-write candidates used one required positional with three
syntactic writes and two required keywords with one write respectively.
Both involve calls. Neither execution paths nor RHS tags are established.
The two-keyword packet is outside the single-slot theorem.

For inference, retain entry evidence separately from the current formal.
Recompute after changing the default, assignment, guard or parent contract.
This assumes successful prefix evaluation, distinct names, trusted token
classification and ordinary dispatch. It does not certify forwarding from
Ruby source, rest arguments or the full generated signature.

### Do reordered required keywords retain their final values?

[KeywordPacket.reorder and exact](../../verification/experiments/method_ast/KeywordPacket.lean)
lift Rebind to arbitrary lists of required keyword names. Given the
same names, Defaults.bindArgs delivers the last executed value for each
name in parent declaration order. The checker accepts exactly matching
name sets with a successful binding satisfying every parent tag contract.
The model assumes unique Ruby names and trusted writes in execution order.
It checks a supplied execution. A whole-method claim requires evidence
covering every reachable execution.

[Replay](../../verification/metrics/keyword_packet.rb) compared 10 Ruby
calls with opposite parent and child declaration orders. Twelve parsed
RBS fixture checks covered missing and extra keys, nullable and strict
booleans and a wrong replacement type. Five unsupported controls include
relative String and optional keywords. Only absolute ::String, bool and
bool? are mapped. Replacing true with nil passed only the nullable case.

No generated application contract, dynamic lookup or RHS inference was
verified here. Require matching selector, actual declaration, complete
write evidence and stable lookup. Recheck when any changes. Next link
the packet to generated signatures and classify missing evidence.

### What if the parent accepts a positional hash?

[KeywordHash](../../verification/lean/KeywordHash.lean) connects the
ArgumentBinding shape rule with KeywordPacket's final bindings. Given
zero positional inputs and exactly one required positional parent slot
without keyword parameters, binding succeeds iff the keyword list is
nonempty. The packed entry model returns the final executed value for
each present name and no value for an absent name. Explicit nil remains
present. This assumes ordinary forwarding of distinct keyword names.
It does not establish Hash iteration order, identity, mutation behavior,
or the conversion from actual VM frames.

[Replay](../../verification/metrics/keyword_hash.rb) checked 96 lookups
from 32 Ruby calls plus empty and no-keyword controls. Its optional
inventory takes four paths in order, for child source, snapshot source,
parent source and generated child RBS. It requires byte-identical child
files and matches direct lexical declarations. It does not infer lookup.

Four partial Lobsters artifacts with the same source at 264d5897 matched
one candidate, not four methods. Both required child keywords were
untyped. The locked dependency source had one positional formal.
Do not apply a same-keyword contract or infer rejection from the shape
difference. Parent dispatch, value tags, RHS evidence and parent use of
the hash remain open. No verified method gain. Next check required hash
reads separately from key presence and value type.

### Can a parent switch its first hash read from brackets to fetch?

[KeywordRead.fetchDiff](../../verification/lean/KeywordRead.lean) proves
that on a successfully packed ordinary hash, the two modeled observations
agree exactly for present keys. An absent key returns nil under brackets
and raises KeyError under fetch without a fallback. Explicit nil yields
nil under both. The typed theorem separately requires evidence about
the final value. No packet is a binding failure.

[Replay](../../verification/metrics/keyword_read.rb) compared 24 Ruby
reads and checked an absent packet. With the same four file arguments
as KeywordHash.audit, one partial Lobsters snapshot supplied a child
declaration with two untyped required keywords and a matching direct
parent source candidate. The first literal key matched one of the
required keywords. Lean checked presence and read equivalence for every
initial binding and sequence of writes in that normalized packet.

This is conditional on reaching this parent with those keywords, trusted
Prism extraction, ordinary symbol keys, unmodified Hash dispatch for both
selectors and default nil. Recheck if the caller set, forwarding, lookup
or prefix changes. Other callers may omit the key. Later reads after
mutation, value suitability and the whole method remain unverified.
No application edit or method coverage credit follows.

### When can later reads reuse a keyword presence proof?

[KeywordEffects.afterWrites](../../verification/lean/KeywordEffects.lean)
characterizes agreement between ordinary bracket reads and single-argument
fetch after a modeled history. A successful initial packet supplies the
presence bit. A write through an alias uses the same object ID. A primitive
write to another object or symbol preserves the bit. Unknown code permits
either bit, so the checker forgets presence until a later known insertion.
An insertion of nil is sufficient. The proof characterizes all allowed
final states for one key, without proving value stability.

[Replay](../../verification/metrics/keyword_effects.rb) enumerated 156
synthetic histories of length zero through three from an initially present
nil. All 62 accepted and 94 refused histories matched Ruby for the tested
alternatives. Opaque calls had retaining and deleting witnesses. The Lean
model also permits arbitrary insertion. This is a test distribution.

For the parent candidate, an ordinary array element update alone does
not delete a key in the enclosing hash. Iteration and conversion calls
may have other effects. Treat them as unknown until dispatch, aliases
and effects are justified. Even after restoring a key, independently
recheck Hash dispatch, normal completion and the identity of the object
read. The model excludes changed hash defaults, lookup hooks and races.
No later application read is certified from syntax alone.

### Can a conversion change the enclosing hash?

[KeywordFootprint.stable](../../verification/lean/KeywordFootprint.lean)
checks a supplied region containing every root and closed under reference
edges. If it excludes the observed object, writes confined to reachable
objects preserve the key bit for any finite execution. A reachable hash
means this certificate cannot decide the effect. It need not be changed.

[Replay](../../verification/metrics/keyword_footprint.rb) varied a callback
capture and a conversion object's back-reference independently. Either
could delete the outer key while the explicit iteration receiver was an
array. The four Ruby cases plus two graph controls passed. The graph
abstracts the references used by those operations. It was supplied by
the fixture, not extracted from the VM.

For application use include block captures, self, globals, newly reachable
objects and any reflection or callback effects for the whole call.
A block that reads the enclosing hash already has access to it. Analyze
its actual writes separately before applying isolation to a nested call.
Opaque effects still invalidate the guarantee. No target coverage credit.

### Does a block read an outer local?

[KeywordCaptures](../../verification/lean/KeywordCaptures.lean) collects
possible objects for reads whose lexical depth exceeds the number of
blocks and lambdas nested inside the analyzed block. Empty object
evidence for such a binding prevents acceptance. The resulting roots plus
ambient roots must fit a closed region excluding the target. Under confined
writes, preserves then transfers the key guarantee.

[Prism inventory](../../verification/metrics/keyword_captures.rb) counted
308 of 942 BlockNodes with an outer local read across 516 app and lib files
(118/398 Lobsters, 18/51 CodeTriage, 118/322 Campfire, 54/171 Writebook).
608 had no detected outer read and 26 were unsupported. Nested blocks
are counted separately. The dependency's eligible first-read block reads
the outer hash, so whole-block isolation cannot justify later lookups.
This is evidence of access only. Next distinguish reads from mutations.

[Tests](../../verification/metrics/keyword_captures_test.rb) cover nine
syntax cases including shadowing and 32 Lean controls. The inventory
does not establish absence of effects. The mapping from Prism to depths
and binding IDs, aliases over time, ambient roots including self, implicit
reads, dynamic dispatch and write confinement remain external. Unknown
captures or reference edges require refusal. No verified method credit.

### Keyword reads between callback effects

[KeywordFootprint.everyRead](../../verification/lean/KeywordFootprint.lean)
characterizes agreement of bracket and fetch at **every** event boundary
for an initially present key. Histories store newest effects first. Reject
havoc and any deletion of the tracked object/key pair. Other keys, other
objects and assignment of nil to the key pass. Deletion followed by
reinsertion passes a final presence check but fails this one. A rejection
does not imply that a read actually occurs in that interval.

[Replay](../../verification/metrics/keyword_prefix_test.rb) compares 85
ordinary Ruby Hash traces of length zero through three plus two Lean
controls. The theorem assumes complete writes, valid identity and symbol
mapping, primitive dispatch and pure reads. Treat unresolved callbacks,
aliases or default hooks as unknown. Recheck when these facts change.
Next extract ordered effects from block bodies and check actual read
positions. No production or generated RBS coverage credit.

### Check only actual keyword observations

[KeywordSites.atSites](../../verification/lean/KeywordSites.lean) proves
that the forward checker accepts exactly when bracket and fetch agree
for every possible modeled state at each marked read. Site witnesses
index reads by preceding writes. Deleting a key and reinserting nil before
the next read passes. Reading between those operations fails. Deletion
after the last read is irrelevant to this particular comparison.

[Prism extraction](../../verification/metrics/keyword_sites.rb) accepts a
single required local parameter, one plain symbol and straight-line reads,
delete and nil assignment. Reject unsupported expressions. Require an
ordinary mutable Hash, pinned primitives, correct initial presence, no
interference and complete trace extraction. These are caller obligations.
The AST translation is experimental. The theorem covers read results,
with no claim about whole-method equivalence or generated RBS.

[Replay](../../verification/metrics/keyword_sites_test.rb) compared 180
initial-state/trace pairs of length one through four against Ruby fetch
behavior. 31 initially present cases passed despite deletion. Ten unsupported
forms were rejected. A local Prism scan of app and lib in Lobsters, CodeTriage,
Campfire and Writebook parsed 516 files and matched zero of 2,507 DefNodes.
Of 93 local-receiver bracket calls with a first symbol argument, 40 had
a direct CallNode parent. Next examine receiver evaluation before an
outer send. These are syntactic counts only.

### Observe the receiver before evaluating arguments

[KeywordReceiver.atReceivers](../../verification/lean/KeywordReceiver.lean)
lifts the site checker to the decision before outer arguments. With the
same navigation mode, agreement of these decisions is equivalent to
agreement on the inner read. The boundary retains the receiver token on
proceed. Safe navigation skips nil only. On a missing key, bracket with
ordinary defaults yields nil while fetch raises before navigation.
A present false value proceeds even under safe navigation.

[Replay](../../verification/metrics/keyword_receiver_test.rb) checked 16
Ruby combinations with an observable argument. [Inventory](../../verification/metrics/keyword_receiver.rb)
found 40 direct receiver shapes in the same 516 files. Of 39 ordinary
calls, 20 have explicit arguments, three have a block without arguments
and 16 have neither. One safe call has neither. These are syntax counts.
They establish neither Hash identity nor presence.

Require the previous trace obligations, token zero exclusively for nil,
unchanged outer syntax, and identical observable state after the read.
Composition assumes the same continuation. Dispatch, argument effects,
block execution and caller rescue are outside the proof. No RBS credit.
Next distinguish argument effects from eventual send outcomes.

### Stop argument evaluation at the first failure

[KeywordArguments.insensitive and sharedFailure](../../verification/lean/KeywordArguments.lean)
reuse ArgumentPrefix. Arbitrary suffixes cannot affect the modeled result
exactly when no argument evaluation starts or the common prefix exits
abnormally. For the same successful receiver decision, initial state and
failing prefix, both versions preserve the prefix state and ordered events
including effects of the failing argument. A successful prefix permits
distinguishing suffixes. Particular suffixes may still agree.

[Replay](../../verification/metrics/keyword_arguments_test.rb) checked 48 Ruby
traces with two positional arguments and a probe send. The receiver decision
separately distinguishes missing fetch and skipped navigation even though
both produce no argument events. Exit tags abstract exception details.
Require faithful deterministic actions and identical state at entry.
Rescue, ensure, implicit conversions and actual application dispatch remain
outside this check. No generated RBS credit.

Of the previous 20 sends with explicit arguments, Prism showed 13 single
string literals, one symbol/string pair, four single calls and two constant
reads. Next separate literal evaluation from lookup and nested sends.

### Literal arguments and execution mode

[KeywordLiterals.ready](../../verification/lean/KeywordLiterals.lean)
specializes the argument prefix to symbol, pooled string and fresh string
actions. In this model they complete normally, preserve prior events and
advance the allocation cursor by the number of fresh strings. The renamed
and aliases theorems show that shifting the starting cursor preserves
pairwise identity within the list. This does not preserve numeric object IDs
or prove anything about references outside the list.

[Mode replay](../../verification/metrics/keyword_literals_test.rb) on Ruby
3.4.10 varied the source directive and VM flag independently. Two evaluations
of the same plain string site shared a frozen object in frozen mode and
produced distinct objects with freezing disabled. The symbol was shared.
Pool identity is supplied evidence. Do not infer it from content alone.
The model excludes allocation failure, tracing, warnings and later mutation.

[Prism inventory](../../verification/metrics/keyword_literals.rb) found
13 single strings and one symbol/string pair with unspecified string mode
across 516 files. All 14 need effective compiler settings for identity-sensitive
use. Invalidate on settings, Ruby version, encoding, literal or pool changes.
No application identity or generated RBS credit. Next isolate observations
independent of string mode, especially payload-only comparisons.

### Per-owner constructor exclusion

[ConstructorRegion.arguments and buildExact](../../verification/lean/ConstructorRegion.lean)
combine MixinFootprint and RestoreEntry. For initializer arguments,
acceptsArgs proves that listed roots cannot reach a modeled hazard and
listed loader trees cannot introduce initializer arguments. For a
built-by-new claim use the stronger acceptsBuild guard. Every restoration
tree, even plain, admits an arbitrary field in this abstraction. An empty
list means no restoration of this owner. A separately proved field invariant
could allow a weaker property. Neither checker establishes Ruby completeness.

Implementation obligations for Assigned::Code follow.

- Preserve existing chain and family exclusions. Require complete roots
  for singleton new and allocate, VM allocation bypasses, inherited
  initialize, super, subclasses, all reentry and post-load hooks. Include
  external callbacks or keep the global veto. Unknown effects are hazards.
- Close each owner/selector graph over all dispatch alternatives, including
  method_missing, send overrides, aliases, method changes and undef.
  An outside addition may include a protected module only when its hooks
  cannot modify the region. Record the effect destination, not just the
  lexical host. Reject missing rows, unbounded targets and stale snapshots.
- Rebuild on changes to load order, files, constants, ancestry, dispatch,
  loader options, implementation or callback registries. Epoch equality
  depends on complete invalidation. Never classify a load by method name
  or permitted_classes alone. Require a separately justified data-only
  decoder with no target allocation, callback or field effects.
- [Replays](../../verification/metrics/constructor_region_test.rb) cover
  inherited initializer replacement by an unrelated include hook, a literal
  selector reaching allocate and a Psych domain callback with no permitted
  classes. Research only. No production relaxation or RBS credit.

### Is an isolated constructor veto stable across files?

[First-transition probe](../../verification/metrics/constructor_veto.rb)
subclasses Assigned::Code without changing its decision. Scan Ruby files
in app, lib and config/initializers. Group individually quiet files, add
each rejected file separately, combine the ones that become quiet and
retry each remaining file against that expanded base. Each base was quiet
and every full input triggered the global veto.

| Local snapshot | Files | Isolated vetoes | Expanded quiet base | Individually retriggered |
|---|---:|---:|---:|---:|
| Campfire | 213 | 7 | 207 | 6 |
| Lobsters | 168 | 5 | 163 | 5 |
| CodeTriage | 103 | 2 | 101 | 2 |
| Writebook | 133 | 4 | 130 | 3 |

[Controls](../../verification/metrics/constructor_veto_test.rb) show
that adding a plain module definition can clear an include veto and
adding a hook can restore it. Recompute with the entire definition
environment on each edit. A first trigger can hide later ones. This
experiment establishes neither a minimal removal set nor construction
safety. Quiet means only that the global flag stayed clear. No production
change or coverage credit. Next track dependencies of mixin classification.

### Recheck a protected region after module edits

[ConstructorRecheck.exact and byRows](../../verification/lean/ConstructorRecheck.lean)
permit replacements and deletions. Start with a closed region. Recheck
every changed owner inside it for a nonempty definition set, absence of
hazards and closure of every outgoing edge. If all other protected rows
retain their membership, success excludes modeled hazards from each
protected root. The incremental check equals full closure testing for
this fixed region under unchanged validity outside the edit set. A failure
can require rebuilding a larger region.

[Eight controls and a Ruby probe](../../verification/metrics/constructor_recheck_test.rb)
show why the edit set must include callers whose constant resolution changes.
A plain A::M and a B::M alias to a module defining initialize share a
terminal name. The synthetic include was quiet in Assigned::Code at this
revision while Ruby selected the alias target's initializer. This concerns
one veto, with no generated RBS finding. Require resolved identities,
invalidate on alias, lexical scope, load or hook changes, and rebuild on
unknown dependencies. The proof does not establish source extraction,
actual dispatch coverage or loader safety.

### Lexical constant snapshots

[ConstantSnapshot.stable](../../verification/lean/ConstantSnapshot.lean)
requires unchanged bindings through the first hit, including earlier
misses. On a fixed ordered path this preserves the selected slot and
object. Snapshot connects that hit to MixinAlias.copy. Rebinding another
slot, even the original source, leaves the copied reference intact.
A later modification to the object itself remains observable.

[Extraction](../../verification/metrics/constant_snapshot.rb) accepts
direct nested modules and bare constant copies in order. Require fresh
namespaces, stable identities, complete load order, direct lexical hits
and no autoloads, hooks, inherited fallback or concurrent changes. Reject
qualified module openings and unknown syntax. Path construction and Ruby
correspondence remain experimental. Rebuild for changes in lexical nesting
or earlier assignments, including newly introduced shadowing.

[Replay](../../verification/metrics/constant_snapshot_test.rb) covers two
Ruby scope choices, five refusals and six Lean controls. In 617 files one
simple constant copy occurred and none passed the whole-file fragment.
Of 228 arguments to calls named include, prepend or extend, 124 were bare
constants and 93 constant paths. These names alone do not identify Module
dispatch. Next resolve direct arguments at their lexical use sites.

### Qualified mixin arguments

[MixinPath.reuse](../../verification/lean/MixinPath.lean) extends the
lexical head certificate with direct child slots read through resolved
object identities. Include the first absent child. A missing child of a
shadowing head does not restart the lexical search. Require unambiguous
slot encoding, stable identity tokens and complete direct bindings.
Inherited constants, autoload, visibility and const_missing require
separate evidence. [Controls](../../verification/metrics/mixin_path_test.rb)
exercise shadowing, absolute lookup and an alias surviving rebinding.

[Prism inventory](../../verification/metrics/mixin_path.rb) searches written
declarations within each application independently. It ignores load order,
alias assignments and runtime hooks, so a candidate cannot discharge lookup.

| Application | Constant arguments | Single final module declaration | Head absent from index |
|---|---:|---:|---:|
| Campfire | 86 | 43 | 43 |
| Lobsters | 50 | 41 | 9 |
| CodeTriage | 7 | 0 | 7 |
| Writebook | 74 | 48 | 26 |

Across 617 files the index yielded 132 candidates among 217 constant
arguments. Calls are selected by name alone. Runtime agreement is
unmeasured. No production or verified method credit. Next compare
candidates with independent owner evidence at the same source revision.

### Can a patch snapshot identify a mixin argument?

[Snapshot audit](../../verification/metrics/mixin_observation.rb) requires
the complete scanned Ruby path set and per-file digest agreement with the
recorded inputs. For an implicit call directly in a named class or module
body, compare its lexical owner and operation with the reflected patch
list. A listed module is name evidence only. Patch lists filter inherited
and library entries and omit owners. Absence cannot refute a call.

Two local Lobsters snapshots each matched all 168 scanned source files.
Of the same 41 candidates, 38 had no corresponding owner row and three
fell outside the direct-body restriction. Runtime identity agreement is
unmeasured. Do not add these duplicate inventories. [Controls](../../verification/metrics/mixin_observation_test.rb)
cover absent and partial rows, stale content and a removed source.

For stronger evidence record the source digest, call span, argument
ordinal, operation, observed receiver and module identities and the
declaration identity in one load epoch. Retain repeated observations,
distinguish missing from conflicting samples and reject cross-run object
ID comparisons. A final ancestor list alone cannot establish which call
introduced a module.

### Agreement over one recorded load

[MixinSamples.exactLog and covered](../../verification/lean/MixinSamples.lean)
reuse OccurrenceAgreement. A site passes exactly when the log is nonempty,
its indices are zero through count minus one in order, and every sample
has the requested key and receiver/module pair. Given faithful rows,
agreement follows at each index below count. This says nothing about
other executions, eventual dispatch or the effects of a hook.

[Reference adapter](../../verification/metrics/mixin_samples.rb) uses
nonnegative integer tokens. Intern the full source revision, process/load
epoch and site (file, byte span, operation, argument ordinal) injectively.
Pass that triple, an independently recorded final count, and the expected
receiver and declaration object tokens from the same epoch. Each row is
the triple followed by index and both observed tokens. A four-element row
marks an unresolved observation. Use stable object handles throughout the
run. Keep the original indices. Do not derive the expected pair from the
samples or count from surviving rows. Truncated suffixes would then pass.

Only observed passes. Invalid, stale, incomplete, unobserved, conflict
and unknown remain separate diagnostics. The checker trusts capture,
partitioning, identity and final count. [Replay](../../verification/metrics/mixin_samples_test.rb)
covers 13 Ruby/Lean cases and four malformed inputs. No application
observations or RBS credit. Next test the producer against repeated sites.

### Loss during observation delivery

[MixinCapture.delivery](../../verification/lean/MixinCapture.lean)
models a serial stream of attempts, including unresolved samples, and
order-preserving delivery with arbitrary losses. With the original entry
count, acceptance is equivalent to full delivery of a nonempty stream
in which every attempt resolved to the expected pair.

[Reference producer](../../verification/metrics/mixin_capture.rb) reserves
an index before yielding, retains unresolved rows on exceptions and uses
strong identity keys for one site. A nested callback can finish first
without changing entry order. Never combine token tables across logs.
The counter is independent of delivered rows but shares the entry hook.
An entirely missed hook or a premature close still requires an independent
lifecycle check. Concurrent collection, actual hook installation, forged
rows and runtime completeness are outside this result.

[Replay](../../verification/metrics/mixin_capture_test.rb) compares 259
Ruby and Lean checks across all traces through length three with matching,
conflicting or failed observations and every delivery subsequence. A nested
conflict also failed closed. This is synthetic evidence only. Next examine
how to detect skipped callbacks using independent site counts.

### Balanced omissions and duplicate callbacks

[MixinTickets.witnessed and balanced](../../verification/lean/MixinTickets.lean)
check an independently observed ordered list of unique entry tickets in
addition to local sample indices. Under faithful attachment of each
ticket to its actual receiver and declaration observation, every witnessed
entry agrees with the target. Duplicate tickets fail even when the total
count matches.

[The synthetic Ruby probe](../../verification/metrics/mixin_tickets_test.rb)
uses TracePoint on a wrapper around include. It issues a ticket per call
and varies collector callbacks from zero to two on each of three entries.
Six permutations of zero, one and two callbacks mask a loss under a count
check. A fresh local sequence generated after collection cannot recover
the missing distinction. Tickets must originate before collection.

The wrapper witnesses entry, not successful dispatch. A shared omission
in both channels, forged ticket associations or TracePoint suppression
can escape detection. Real load coverage remains unmeasured.

### Required fields of an implicit positional Hash

[KeywordFields.principal](../../verification/lean/KeywordFields.lean)
specializes KeywordHash.lookup to a nonempty family of calls. For one
key, inference succeeds with tags contained in an allowed set iff every
packet has that key and its value tag belongs to the set. Hence the union
is least by inclusion for the supplied calls. Duplicates do not affect
containment. Missing is distinct from a present nil. This is a field
projection, with no theorem about a whole record or caller correlations.

For Generate, require exactly one required positional parameter, no
keyword formals, zero explicit positional arguments and a nonempty known
symbol packet. Preserve label identity and final value per key. Reject
unknown spreads, duplicate source labels without evaluation evidence,
unknown dispatch, incomplete callers and stale forwarding facts. Explicit
positional hashes, optional defaults and keyword receivers require separate
binding evidence. Unknown value types cannot be silently omitted. Recheck
before reads after mutation. A caller inventory is not a public API bound.

[Replay](../../verification/metrics/keyword_fields_test.rb) checked 62
field projections for zero through two callers, parsed synthetic positional
RBS records for successes and distinguished empty double-splat from an
explicit empty hash. Tag classification, RBS subtyping, actual gem output
and application coverage remain open. Next check the implicit packet
against the implementation's positional slot and actual RBS.

### Entry records versus later reads

[KeywordTransfer.entry and exact](../../verification/lean/KeywordTransfer.lean)
connect the least field union to entry and classify preservation at a later
boundary. Given complete effects on one resolved location, a required field
must be present with an allowed tag in every possible final state. Deletion,
an incompatible overwrite and unknown effects invalidate transfer. A later
definite compatible write restores this field property on reaching paths.
The model assumes normal continuation, faithful value tags and stable
identity. Rebinding the parameter requires new location evidence.

[Counterexample replay](../../verification/metrics/keyword_transfer_test.rb)
runs from a separate checkout of 50aae6cd with
`bundle exec ruby -Itest /absolute/path/to/keyword_transfer_test.rb`.
The original flow test passed 19 assertions. The new replay passed nine
assertions and eight Lean guards. It exercises actual experimental gem
generation and parses the two positional field types for each synthetic
class. All three entry records were compatible. Direct clear and deletion
through an alias invalidated the downstream field, while the unchanged
case passed. The experimental generator emitted String for all three
public results. Ruby returned a string and two nils. The frozen check
reported zero diagnostics. This replay deliberately detects the historical
discrepancy and must be revised for a repaired generator.

Do not promote this rule on entry agreement alone. Require transitive
mutation and escape evidence before every subsequent use. Effects and
the initial literal tag are supplied manually here. The checker does not
prove extraction, the whole method, or any application result. Next
derive the alias and deletion events from the fixture AST.

### Derive field transfer effects from local aliases

[KeywordAliasAst.preserves](../../verification/lean/KeywordAliasAst.lean)
proves that lowering a straight-line fragment to newest-first effects
preserves the field check, including refusal, relative to direct evaluation
of the fragment. Start with one parameter and empty effects. Every admitted
local is an alias of the entry packet. Copies preserve it. Clear removes
the field and delete removes it only on a matching symbol.

[Prism adapter](../../verification/metrics/keyword_alias_ast.rb) now feeds
the pinned 50aae6cd replay above without a manually selected mutation
trace. All three prior classifications reproduced with 15 assertions.
[Alias replay](../../verification/metrics/keyword_alias_ast_test.rb) matched
42 Ruby executions, rejected nine unsupported shapes and checked one
unbound local. Unknown syntax is not evidence of preservation.

Require a normal path, primitive operations on an ordinary symbol-keyed
Hash, correct local binding, no intervening mutation and a pinned final
send. The property ends before entering the callee. Method selection,
Prism extraction, the initial tag and linking record labels to reads are
still trusted. This is research-only evidence. Next check actual callee
reads and reject mismatched labels or replacement dispatch.

### From literal label to caller-visible result

[KeywordResult.preserves](../../verification/lean/KeywordResult.lean)
specializes the same lowering theorem as required-field checking to the
result of a primitive bracket read. A missing field produces nil under
ordinary Hash defaults. A nil-compatible return can therefore pass while
a required field fails. Both forwarding methods must return their final
send directly for the caller to observe this same result.

[Linker](../../verification/metrics/keyword_result.rb) follows a single
string label through a local forwarding body to a literal symbol read on
the reader parameter. It rejects ambiguous local definitions and unsupported
syntax. The pinned 50aae6cd replay parsed three return types per class.
All three matched the unchanged sample. The other two samples each
disagreed with all three String returns. These are two synthetic mutation
cases with propagated results, not six independent findings. The replay
passed 18 assertions. [Controls](../../verification/metrics/keyword_result_test.rb)
checked one link, eight refusals and four result projections.

The theorem concerns the lowered fragment. Source and RBS parsing, scalar
tag encoding, actual method selection and unchanged default behavior are
assumptions. A unique local definition cannot rule out a prepended method,
a reopened class or a subclass override. Next pin each send to its actual
implementation before accepting a linked result.

### Dispatch observations on the record regression

[Fixture instrumentation](../../verification/metrics/keyword_dispatch.rb)
pins the original Ruby bodies and native Hash methods before execution.
It compares entry order, receiver identity, definition owner, selector
and reflected Method identity on the current thread. The same original
packet must receive the modeled mutations and bracket read. Explicit
mutation selectors in the trace expectation are an independent fixture
oracle. The Lean input still comes from the AST.

[Regression replay](../../verification/metrics/keyword_transfer_test.rb)
passed 21 assertions at 50aae6cd and 29 with VERIFY_RECORD_GUARD=1 at
3abea36f. In both runs the three synthetic traces matched. The guarded
version retained both record arguments and all three String returns in
the positive case. It emitted untyped at both arguments and all three
returns in each mutation case, so those signatures receive no proof
credit. Both frozen checks exited zero.

[Invalidation controls](../../verification/metrics/keyword_dispatch_test.rb)
reject subclass and singleton overrides, same-owner redefinition and
prepend even when returned content agrees. Two baseline pins pass.
This reduces uncertainty for those executions only. TracePoint coverage,
source-to-body provenance, stable lookup during observation and primitive
semantics remain assumptions. It does not establish safety of every
accepted forwarding graph. Next check the guarded graph fixed point.

### Least closure for read-only record forwarding

[RecordClosure](../../verification/lean/RecordClosure.lean) models the
in-place scan in Parameters.record_sites at 3abea36f. Each rule names one
candidate and the consumers that must already be admitted. Begin empty.
A pass only adds new names. A strict pass increases cardinality, bounded
by the number of rules. With N rules, N+1 passes suffice including the
final unchanged pass. The result contains exactly the names with finite
derivations (least). Permuting rules preserves membership (order). A set
where every rule for a member needs another member stays excluded (blocked).
This covers self-dependency, mutual recursion without independent support,
missing definitions and callers depending on them.

Transfer lifts any locally preserved predicate to the result. For record
safety this leaves substantial obligations. Every action on the packet
must be modeled, every possible callee included, and every local rule
must preserve the field given safe consumers. In particular, distinct
runtime targets must be conjunctive dependencies. Separate rules with
the same head represent alternatives. Rebuild from empty after removing
a rule or adding an obligation. This is not a proof of the AST classifier.

[Replay](../../verification/metrics/record_closure_test.rb) runs with
`bundle exec ruby -Ilib SCRIPT` in the pinned Generate checkout. All 512
directed three-node graphs including self edges were encoded as synthetic
Ruby methods and compared in forward and reverse definition order with
Lean membership. A separate Lean guard covers an absent dependency.
No application slots or method certificates are claimed.

### Right-biased record merge

[RecordMerge.original, membership and exact](../../verification/lean/RecordMerge.lean)
model a single key of a primitive non-destructive merge into a distinct
destination. The source cell is unchanged. Every present patch value wins,
including nil and false. Keep the old alternatives only if the patch can
omit the key. The computed result set is exact for the Cartesian product
of input alternatives. Require nonempty input sets for coverage credit.
Correlated alternatives may make the result conservative.

[Replay](../../verification/metrics/record_merge_test.rb) at bd0fc1a9
with the positional-record experiment enabled passed 174 assertions and
69 Lean guards. It checks 49 packet pairs, a shared mutable string and
five generated three-method flows. All 15 generated return unions contain
the observed result but also additional alternatives. In the synthetic
integer overwrite, the generated result retains String and nil. This
suggests precision potential, not an application coverage gain.

Require known symbol keys, primitive lookup, no merge block, ordinary
defaults, unchanged source during argument evaluation and stable state
until the read. The model starts after argument evaluation. Unlisted
keys of an open record are not necessarily absent. A fresh outer hash
does not imply fresh values. Mutating a retained string through the copy
was observable through the source. No whole-object equivalence follows.
Next separate guaranteed presence from possible extra keys.

### Unlisted is not evidence of absence

[RecordWidth.precise and unlisted](../../verification/lean/RecordWidth.lean)
classify the patch field of a primitive merge. Given nonempty base
alternatives, proved absence preserves them, an optional field adds its
possible values, and a required field replaces the base alternatives.
An unlisted field without any other evidence can supply every value token.
A sound bracket-result bound must then cover the full tag image. Refuse
narrowing unless another fact constrains the key. Require feasible
alternatives and account for mutation up to the merge.

[Steep 2.1.0 replay](../../verification/metrics/record_width_test.rb)
rejects both an extra label in a literal and a declared wider record
passed to a narrower formal. But starting with a matching annotated record
and adding that label with indexed assignment passes. Merging into the
same base then reads an integer instead of the original string. This
distinguishes a checker observation from a runtime constraint. It is a
synthetic comparison with a void signature, not a generated RBS finding.
Use construction and mutation evidence for absence, and invalidate it on
unknown writes or alias escape. Next derive absence from those histories.

### Recover absence from a patch history

[RecordHistory.correspondence, preservesAll and merged](../../verification/lean/RecordHistory.lean)
connect KeywordTransfer effects to RecordWidth. For a tracked key, a
definitely absent patch field is necessary and sufficient to preserve
the cell for **every** base hash. One particular base could still agree
with an overwrite. Newest relevant writes dominate. An unknown write
after deletion loses the guarantee. A later definite deletion restores
it on normal paths if the same object and primitive semantics persist.
Assignment of nil leaves a present field.

[Prism extraction](../../verification/metrics/record_history.rb) starts
at a fresh literal, follows direct copies and accepts a final tracked
local after literal stores, delete or clear. It refuses escapes and
unknown syntax. [Replay](../../verification/metrics/record_history_test.rb)
checks both presence and merged result tags for 255 synthetic histories,
five unsupported shapes and two unknown-order controls. Ruby extraction
and tag encoding are experimental. Require ordinary Hash primitives,
complete alias and write histories, no concurrent effects and unchanged
patch identity through merge. No application or generated RBS credit.
Next combine alternative branch histories without assuming all paths
perform the same writes.

### Branch alternatives before merge

[RecordBranches.mergedPaths](../../verification/lean/RecordBranches.lean)
joins two histories by union of possible field states and then applies
common effects. Required on one path and absent on another yields an
optional field. An unknown path blocks narrowing until a definite common
write or deletion. For dependency analysis, the set of possible values
grows with additional feasible branches while a guarantee of presence
may disappear. Keep these two orders separate.

[Replay](../../verification/metrics/record_branches_test.rb) covers 128
pairs of Ruby paths and two unknown controls. The result is exact for
the supplied alternatives and independent base states. Require complete
normal paths, faithful per-path alias resolution, the same tracked object
after the join and stable primitive dispatch. Predicate feasibility,
correlation with the base and Ruby AST extraction are outside this check.
No application credit.

### Correlated merge operands

[RecordCorrelation.stable](../../verification/lean/RecordCorrelation.lean)
uses PredicateTree.reuse. For one key, pair the arms of two evaluations
of the same modeled guard when all inputs read on the first evaluation
are unchanged. Require ordinary right-biased Hash merge without a block,
faithful cells at merge time and stable dispatch. For example, take
`flag ? {x: 2} : {x: "book"}` and then `flag ? {x: "book"} : {}`.
Both paired results have a String. Switching from true to false between
evaluations exposes 2. Repeating a Ruby call does not establish stability.
Without stability, `independent` permits the paired bound exactly when
both cross outcomes already belong to it. Otherwise keep the wider bound.

[Ruby replay](../../verification/metrics/record_correlation_test.rb)
matched 256 assignments of absent, nil, String and Integer representatives.
Independent choice added a cell in 54. This concerns one key, not whole
record combinations. A Prism screen of 617 files under app, lib and
config/initializers across the four targets found no one-argument merge
with direct if expressions on both sides among 54 calls. The screen
allows one layer of parentheses and does not follow locals. No AST proof,
gem implementation or generated RBS credit follows from this experiment.

### When can a merge forget the base value?

Of the 54 syntax sites above, 12 have a direct local operand, none on
both sides. Nine use a local receiver and explicit symbol keyword keys
without a block. These are candidates only. Receiver class, lookup and
value dependencies remain unchecked.

[RecordDemand.dropBase](../../verification/lean/RecordDemand.lean)
characterizes independence from arbitrary base cells for each allowed
patch cell. Every patch alternative must contain the key, including
present nil. Separately establish reachability and patch coverage.
For a fixed patch, `reuse` preserves the output cell exactly when the
patch contains the key or the base cell stays equal. Keep dependencies
of patch evaluation itself (consider `h.merge(x: h[:x])`), dispatch,
normal completion and other keys. This does not preserve order, object
identity, effects or the entire result. A block can retain the old value.
[Ruby replay](../../verification/metrics/record_demand_test.rb) checks
64 before/after comparisons plus that exclusion. No RBS coverage credit.

### Contract applicability across propagation

[RecordRead.propagate](../../verification/lean/RecordRead.lean) combines
ReceiverTransfer.compose with RecordDemand.reuse. The contract describes
one output cell on applicable receivers. Both propagation edges must
preserve applicability for every modeled alternative. Keep the receiver,
dispatch and default evidence even when direct base dependence disappears.
For a fixed source, unchanged read observations suffice for output reuse.
An omitted patch also requires the original cell to agree.

For ordinary nil-default Hash reads, missing and present nil agree under
`h.merge(x: h[:x])`. In `h.merge(x: h.fetch(:x) { h[:y] })` retain
presence and check the fallback only on a miss. These sufficient checks
can reject equal results. A custom default such as Hash.new(2) breaks
the first interpretation on a miss. Reject unverified overrides, default
procs, mutation during reads, conflict blocks and unsupported fallbacks.
Assume faithful tokens, pure normal evaluation and complete receiver edges.
Neither dispatch nor applicability preservation is inferred from a nominal
Hash type. [Replay](../../verification/metrics/record_read_test.rb) checks
80 synthetic outputs and two controls. Ruby extraction, edge evidence,
generated RBS and application coverage remain open.

### Checking applicability on finite receiver edges

[RecordEdge.exact](../../verification/lean/RecordEdge.lean) characterizes
the Boolean edge check as preservation of the supplied eligibility test.
[RecordEdge.checked](../../verification/lean/RecordEdge.lean) uses two
successful checks, a matching start and an actual modeled path to discharge
both edge premises of RecordRead.propagate. An empty edge list alone
cannot witness a path. An ineligible source creates no obligation.
The required vector must independently cover all relevant dependencies
in a fixed order. Unknown slots and truncated rows cannot match it.

[Ruby replay](../../verification/metrics/record_edge_test.rb) specializes
to an absent symbol read in a conflict-free merge. Even with ordinary
Hash#[] and nil stored default, overriding default alone changes the read.
Check merge, [], default and nil-default configuration together. Six
controlled receivers plus two incomplete rows exercise 64 pairs of
outgoing edges. This assumes trustworthy reference methods and snapshots,
complete edges, pure evaluation and stable lookup. A runtime sample cannot
establish coverage of dispatch alternatives or exclude refinements.
No generated method or application credit.

### Deriving checks from a modeled merge expression

[RecordSchema.checked and transfer](../../verification/lean/RecordSchema.lean)
derive requirements per receiver from RecordRead.Source and the input
cells. Acceptance is equivalent to merge evidence plus a successful
guarded patch evaluation equal to the ideal patch. A checked edge carries
this property to its destination using that destination's own path.
Recompute on presence changes. A fetch hit, including nil, skips the
fallback. A missing [] key needs default dispatch and configuration.
These are implementation obligations under this policy. Observationally
equivalent replacements may still fail the policy.

[Replay](../../verification/metrics/record_schema_test.rb) removes one
evidence kind at a time on 27 synthetic Ruby paths. It compares 135
decisions with C call traces and separate changes to default dispatch
and stored default. C traces alone can omit the default dependency.
Assume faithful normal symbol-key cells, trusted primitive tokens, pure
supported expressions, valid value-producing fallbacks and complete edges.
The theorem does not check Ruby parsing, evidence provenance or the
library contracts themselves. No application or RBS credit.

### Lowering one-key merge syntax

[RecordSyntax.preserves and guarded](../../verification/lean/RecordSyntax.lean)
prove that normalized expressions lower to valid value sources and preserve
their result under the modeled checks. The [Prism adapter](../../verification/metrics/record_syntax.rb)
accepts a single symbol keyword on a local receiver, nil, registered symbol
constants, same-local indexing and parameterless single-expression fetch
fallbacks up to depth 16. Require an error-free parse. Carry the key table
and a fixed, injective symbol table with the term. Reserve zero for nil,
1 through table size for symbols and disjoint tokens for other values.
Re-encode on table changes. The proof starts after lexical validation.

[Replay](../../verification/metrics/record_syntax_test.rb) matched 63 Ruby
outputs and rejected 15 unsupported forms including shadowing and mutation.
In the 54-call screen the initial subset matched zero. Registering literal
symbols found two syntax candidates, one each in Campfire and Writebook.
No target code was executed. Receiver identity, primitive lookup, faithful
table extraction and actual RBS correspondence remain unchecked.

### Distinguishing Parameters from Hash at a merge

Both candidate sites above have a controller call path passing a
require/permit result. Under ordinary Rails dispatch and successful
evaluation this points to ActionController::Parameters. Keep this
receiver separate from Hash even when both support merge. In a plain
Hash a symbol write can leave the same spelling's string entry unchanged.

[ParametersMerge.observation and aliases](../../verification/lean/ParametersMerge.lean)
compose the lowered symbol patch with canonical key lookup. On a single
symbol-valued keyword without a block, both spellings observe the new
token, unrelated modeled cells and the permission bit are preserved.
Assume ordinary indifferent access, stable scalar tokens, standard
conversion and wrapper construction. The theorem is about stored cells
and permission, not nested contents, identity, callbacks or persistence.

[Replay](../../verification/metrics/parameters_merge_test.rb) uses
synthetic receivers and compares four key observations and the permission
bit per case. Run with ruby and the intended Action Pack, Action View and
Active Support lib directories first on the load path. The two target
lockfiles specify Rails 439aad5a. Static paths do not establish exhaustive
callers or runtime dispatch. No application method or RBS credit.
All 32 cases and the plain Hash control passed on both 439aad5a
(8.2.0.alpha) and 8.1.4.1. The former accepts variadic inputs and a
block while the latter declares one required argument. This comparison
only exercises their common single-argument subset.

### Passing a scalar permit result into a merge

[PermitTransfer.retained and transfer](../../verification/lean/PermitTransfer.lean)
reuse StrongParameters.permittedScalar, ArgumentBinding.takes_iff_binds
and ParametersMerge.observation. Under normal completion a scalar filter
can retain a key by exact name or by the base name of a Rails multiparameter
key. For example, permit(:x) can keep x(1i). A present nil is distinct
from omission. Inferring a closed record from filter names alone is unsound.

The one-argument shape binds. The modeled callee receives that value
unchanged and immediately merges one symbol constant. The resulting
permission flag is true and unrelated cells retain their filtered state.
Binding alone does not establish argument identity, intervening effects
or target resolution. Require a successful Parameters input, ordinary
dispatch, stable cells, faithful scalar classification and suffix parsing.
Nested filters, config-dependent rejection and arbitrary pre-merge code
remain outside this result. No application or RBS credit.

[Replay](../../verification/metrics/permit_transfer_test.rb) matched 126
synthetic cases per version on Action Pack 8.1.4.1 and Rails 439aad5a.
Seven spellings, six values and three filter selections include repeated
selections when the base name and the exact key coincide.

### Checking multiparameter names

[PermitSuffix.exact](../../verification/lean/PermitSuffix.lean) proves
that the finite recognizer accepts precisely a given base followed by
an opening parenthesis, one or more ASCII digits, an optional lowercase
i or f and the closing parenthesis at the absolute end. PermitSuffix.selected
replaces the supplied parent in PermitTransfer.retained with a search of
the active scalar filters. Recompute when filters change. A failed search
only excludes a suffix match against these filters. Exact keys still pass
the name check. For example x(1)(2) matches x(1) and does not match x.

Assume canonical key IDs with faithful codepoints and exact name equality,
standard scalar classification and normal Rails completion. This checks
a grammar independently of the Ruby regexp engine. The bounded search
tries candidate lengths and is intended for replay, with no claim about
production cost. [Replay](../../verification/metrics/permit_suffix_test.rb)
includes non-ASCII digits, newlines and parenthesized base names.
All 76 key/filter pairs matched on both Action Pack 8.1.4.1 and Rails 439aad5a. No application coverage credit.

### Which scalar filter edits can a caller observe?

[PermitDiff.exact](../../verification/lean/PermitDiff.lean) gives a
decision procedure for two filter lists on the same input followed by
the same one-key symbol merge. A pure observation of a single stored
cell changes exactly when the merge targets another canonical key,
retention changes and the observer distinguishes the input value from
absence. Recompute suffix matches on each side. Overwriting x can still
leave an observable change at x(1i).

[Replay](../../verification/metrics/permit_diff_test.rb) compares four
filter lists in all ordered pairs, including identity controls, across
four inputs, two key spellings and two overwrite targets. Of 256
synthetic comparisons per Rails version, 42 changed presence, 28 changed
the indexed value and 14 changed truthiness. These overlap. Present nil
is visible to key? alone and false also changes the indexed value.
Action Pack 8.1.4.1 and Rails 439aad5a agreed with Lean.

Assume normal completion on both sides, stable dispatch, the same scalar
tokens and faithful observation functions. Changing filter order can
change keys order even when every cell agrees. Do not infer preservation
of iteration, logging, exceptions or the whole method. No target credit.

### Observing key order after a common write

[PermitOrder.preserved](../../verification/lean/PermitOrder.lean) gives
an exact criterion for equal key sequences after a common single-key
merge. Either the sequences were equal, or one was the other with the
previously absent merge key appended. Overwriting an existing key keeps
its position. A write cannot hide a permutation of two existing keys.

The model visits filters in order, writes an exact scalar hit first,
then traverses matching multiparameter keys in input order. First
insertion fixes position. PermitOrder.selected proves that membership
in this sequence agrees with the earlier scalar retention model given
complete scalar keys. Ordering additionally requires faithful input order,
indifferent key normalization and standard Rails dispatch. Assume both
evaluations complete normally. Equality here concerns keys alone.

[Replay](../../verification/metrics/permit_order_test.rb) matched 135
output sequences on each of Rails 439aad5a and Action Pack 8.1.4.1.
Among 540 synthetic filter pairs per version, 103 had equal mappings
but different output sequences. In 45 pairs different input sequences
converged after the common merge. No application coverage credit.

### Ordered scalar pairs across filter edits

[PermitPairs.exact](../../verification/lean/PermitPairs.lean) proves
that equality of the post-merge key sequences is necessary and sufficient
for equality of the modeled ordered pairs when only filters change.
PermitPairs.normal derives each emitted value from PermitOrder.selected
and ParametersMerge.observation. Each key carries the common input token
unless it is the merge target, in which case it carries the common patch
token. PermitOrder.preserved therefore applies to pair sequences too.

Require the same ordered scalar input, faithful tokens, same write and
ordinary successful evaluation. Changing the patch from y: :a to y: :b
preserves keys but changes pairs. The result does not cover effects of
an iteration block, object identity, nested conversions or exceptions.
[Replay](../../verification/metrics/permit_pairs_test.rb) matched 135
each_pair sequences including nil and false, and checked the equivalence
on 540 pairs per version on Rails 439aad5a and Action Pack 8.1.4.1.
No application or RBS credit.

### Policy-dependent completion of scalar permit

[PermitPolicy.same](../../verification/lean/PermitPolicy.lean) compares
filter or strictness changes on a shared ordered input and common merge.
Compare the ordered rejected keys first. With strict checking, rejection
contains each input key absent from the filtered output and outside the
configured exemption set, including non-scalar values dropped by a scalar
filter. Exemption suppresses rejection without inserting a field.
The later merge cannot hide an earlier exception. If both error lists
are empty, PermitPairs.exact reduces pair equality to output key order.

The observation is either UnpermittedParameters with its ordered params
or the normal pair sequence. Assume ordinary dispatch, accurate input,
scalar keys and configuration. Only disabled and raise policies are
covered. Logging, other exceptions and side effects remain outside scope.

[Replay](../../verification/metrics/permit_policy_test.rb) matched 24
normal sequences and 12 ordered exception payloads per version on Rails
439aad5a and Action Pack 8.1.4.1. No application coverage credit.

### Restoring prior decisions without circular evidence

[DecisionReuse.conservative](../../verification/lean/DecisionReuse.lean)
characterizes adding cached claims as facts in a fixed positive rule graph.
The least closure stays identical exactly when every added claim already
has a finite derivation from current rules. DecisionReuse.witness allows
rechecking a smaller subgraph. Check each witness rule against current
evidence, then solve the witness from empty. Never initialize it with
the claims being validated. A two-node cycle alone yields neither claim.
Restoring one past result into that cycle yields both.

Use identities covering the exact slot, type and premises. For overloads,
revalidate the full alternatives and argument provenance before admitting
a rule. A changed dependency can remove a rule even when its displayed
return type stays the same. The theorem concerns equality of derivable
sets. Soundness still needs RecordClosure.transfer's local obligations.
It does not establish that a Ruby checker, cache key, negative guard or
bounded iteration implements this graph.

[Replay](../../verification/metrics/decision_reuse_test.rb) compared all
256 two-node graphs over subset premises with four cache subsets each.
Lean matched the independent Ruby closure in 1024 cases. Adding cached
seeds changed the closure in 320. This is synthetic, with no KPI credit.

### Restoring a decision across multiple call paths

[DecisionPaths.sound](../../verification/lean/DecisionPaths.lean) requires
a nonempty inventory and at least one sufficient proof for **each**
required path. Distinguish the call site, argument slot and feasible
normal alternative. A different proof of the same obligation can replace
a lost proof. A proof for another alternative cannot. For fixed paths
and claim mapping, DecisionPaths.restore transfers the cached closure
criterion. Rebuild the inventory when callers or overloads change.

[Replay](../../verification/metrics/decision_paths_test.rb) compares 256
synthetic tables. An existential check would accept 22 partially supported
tables. Two calls on one line share a selector but have distinct byte
offsets. Integer conversion at the second site can deliver an Integer
or nil. A raising conversion never enters the second call. Keep exception
effects separate from argument types.

The Ruby fixture and proof IDs are manually connected. Require an
independently complete path inventory, current rule soundness and faithful
proof-to-slot binding. An omitted path is invisible to this check.
No automatic extraction, gem certification or RBS coverage credit.

### Independent inventory for direct argument conversions

[Prism scan](../../verification/metrics/decision_inventory.rb) enumerates
direct implicit-receiver calls to one selector in a fixed source. It
recognizes a single positional integer literal or a bare Integer call
on a string literal. An exception flag other than literal true adds a
possible nil outcome. This overapproximation can include unreachable
outcomes. Unknown direct forms reject the whole inventory.

[DecisionInventory.required](../../verification/lean/DecisionInventory.lean)
checks exact row alignment and requires a current derivation per listed
alternative. The code is injective for byte offset and nil flag within
one immutable file and slot. Regenerate both inventory and claim binding
when source changes. [Replay](../../verification/metrics/decision_inventory_test.rb)
uses three same-line sites after multibyte text, four alternatives, ten
row or proof mutations and seven unsupported inputs. Proof seeds are
synthetic. This does not establish parser fidelity, standard Integer
dispatch, reflective call coverage or Ruby type validity.

Two of four overload fixtures at 32b699ff were representable. Keyword
and parallel assignment cases were held. The four-app screen found zero
direct implicit-receiver sole arguments of the supported Integer call
form in 617 files. No application or RBS credit.

### Argument provenance for adjacent parallel writes

[DecisionSlots.position](../../verification/lean/DecisionSlots.lean)
proves name lookup selects the corresponding evaluated RHS position for
distinct local targets of equal arity. DecisionSlots.originRequired
requires the matching slot, call offset, source offset and normal
alternative alongside a derivation. Within one file revision require
unique call offsets, one formal per call and an independently validated
keyword ID table. Rebuild the proof mapping when the source changes.

[Prism extraction](../../verification/metrics/decision_slots.rb) handles
a sole positional or named keyword argument and a directly preceding
flat parallel write. Reject unknown origins, duplicate targets, rest,
nested destructuring and intervening statements. All four direct and
indirect fixtures at 32b699ff yielded origins. The nullable flags were
true, true, false and true. This assumes ordinary Integer dispatch,
no captured-local mutation and a faithful formal binding. Extraction
and proof-to-source association remain trusted.

[Replay](../../verification/metrics/decision_slots_test.rb) matched 58
Ruby bindings against Lean, rejected eight unsupported inputs and
checked a direct keyword. Separate Lean controls rejected changed
keyword, positional substitution and source substitution. No gem or
application verification credit.

### Binding argument proofs to current evidence

[DecisionRevision.current](../../verification/lean/DecisionRevision.lean)
requires a ticket for each listed origin and normal alternative. The
ticket must match the current source bytes, dispatch identities, claim
and proof node. The node must also be derivable from current rules.
A missing manifest entry fails even if the old proof node survives.
Regenerate the manifest independently. Token completeness and correct
source, dispatch and claim extraction remain external obligations.

[Replay](../../verification/metrics/decision_revision_test.rb) keeps
the Prism offsets and nullable flag fixed. Replacing a one-digit string
with a letter changes a conversion with exception disabled from Integer
to nil. Overriding Integer also changes the result with unchanged source.
The conservative check rejects stale evidence even if a wider type still
holds. Of 32 synthetic combinations only unchanged context and binding
with a grounded cycle passed. Missing manifest evidence failed separately.
Dispatch and claim IDs are supplied by the fixture. No automatic runtime
invalidation, gem certification or application credit is implied.

### Dispatch evidence from live method identities

[DecisionDispatch.accepted](../../verification/lean/DecisionDispatch.lean)
connects PartialLookup.sound to DecisionRevision.current. Each accepted
origin has a current proof node and the recorded definitions win for
every completion of the supplied lookup paths. Require a complete ordered
selector inventory. A missing dependency must be an unresolved path,
never silently omitted from the list.

[Replay](../../verification/metrics/decision_dispatch_test.rb) interns
selector, owner and UnboundMethod for one receiver within one Ruby process.
It supplies the observed winner as a singleton path. Seven live snapshots
and two unavailable-path controls passed. An unrelated addition and
removing a temporary override allowed reuse. Redefinition and prepend
invalidated evidence even when the final value agreed. A changed winner
requires rechecking and alone says nothing about behavior change.

Trust ordinary reflection and the lifetime of the shared identity table.
These IDs cannot be compared across processes. The probe does not verify
the ancestor traversal or account for refinements, super dependencies,
mutable state, method_missing or concurrent edits. Source and claim
binding remain fixture inputs. No application or RBS credit.

### Rechecking a reached super continuation

[DecisionSuper.accepted](../../verification/lean/DecisionSuper.lean)
specializes revision tickets to one selector with a fixed continuation
per definition. PartialSuper.pathExact makes the recorded sequence valid
for every filling of unknown slots on the supplied path. An unknown or
blocked required step rejects reuse. Unknowns after the first stopping
body are irrelevant to this observation.

[Replay](../../verification/metrics/decision_super_test.rb) compared
Method#super_method with TracePoint call owners across five synthetic
snapshots and three partial paths. The entry method stayed fixed.
Redefining the parent changed the result and rejected reuse. Redefining
the grandparent while the parent stopped preserved reuse. Inserting a
forwarding module changed the reached sequence even with equal results.

The single-selector fixture knows which definitions always forward.
Do not infer this flag for all inputs from one execution. Conditional
super, changed arguments, other sends, mutable state and exceptions need
separate obligations. Trust live method identity in one process, stable
lookup, complete paths and faithful flags. No application or RBS credit.

### Conditional super and caller-visible change

[DecisionConditional.replayTicket](../../verification/lean/DecisionConditional.lean)
computes forwarding from each input environment. For the same definition
table across revisions, matching reached IDs and equal reads from the old
trace preserve the modeled result and read trace on compatible paths.
Assign a fresh ID to a changed body. Compare each input separately.

For x || super with a replaced terminal parent, affected distinguishes
the two terminal read slots exactly on nil and false. The visible theorem
additionally requires the chosen observation of the two parent results
to differ. A fallback changing nil to false changes the returned value
but preserves a caller's truthiness branch. Zero and empty strings skip
the parent.

[Replay](../../verification/metrics/decision_conditional_test.rb) matched
216 synthetic comparisons using Ruby call traces. The replaced method
was reached in 72, the value changed in 60 and truthiness changed in 32.
The counts overlap. Assume faithful pure bodies, fixed input forwarding,
stable reads, complete dispatch evidence and ordinary completion. Effects,
exceptions, arbitrary guards and automatic body extraction are outside
this result. No application or RBS credit.

### Super on the left of a short circuit

[Prism screen](../../verification/metrics/super_forms.rb) takes target
roots and counts the nearest conditional or short-circuit context within a def.
Across 617 files in app, lib and config/initializers the 58 super sites
split into 24 Lobsters, 8 CodeTriage, 17 Campfire and 9 Writebook.
Five sites were in conditional arms, one in a left AND operand and one
in a left OR operand. None matched right OR. The other 51 are unclassified.
Nesting alone does not prove reachability.

[SuperLeft.preserved](../../verification/lean/SuperLeft.lean) compares
both the returned value and whether the fallback ran for super || work.
The parent runs first. Equal observations require equal parent truthiness
and equal selected values. SuperLeft.completed transfers successful
observations across completions of the partial parent chain. Unknown
fallback results are allowed only when skipped.

[Replay](../../verification/metrics/super_left_test.rb) checked 36 Ruby
runs, 36 missing-evidence controls and six syntax contexts. Of 630
unordered pairs, 48 returned equal values with different execution events.
Assume faithful normal results and pure modeled parent bodies. The event
bit does not establish equality of effects, exceptions or full traces.
No target execution, source lowering proof or application coverage credit.

### Both arms call super with one array

Of five conditional-arm sites, three use bare forwarding. The other
two belong to one method. The [shape scan](../../verification/metrics/super_array.rb)
identified one pair across 617 files. The arrays have five and three
elements and both end in a read of the same formal. One arm has a
preceding statement. A shared local name does not establish equal values.

[SuperArray.same and lengthChanged](../../verification/lean/SuperArray.lean)
separate the one positional argument from its element count. For fixed
distinct prefixes, whole-array equality requires equal branch choice
and equal final elements. Different prefix lengths expose a branch
change even when the last element stays equal. A last-only observer
depends only on the final value. Assume normal element evaluation and
ordinary array semantics. Prefix writes, evaluation effects, actual
parent binding and its observation remain open.

[Replay](../../verification/metrics/super_array_test.rb) matched 25
synthetic packets and rejected four unsupported forms. Of 300 unordered
comparisons, 30 differed as arrays while agreeing on the last element.
No application execution or RBS credit.

### Conditional field write before array forwarding

[SuperOrWrite.reaches, packet and edit](../../verification/lean/SuperOrWrite.lean)
model a conditional ivar write followed by a single array send. The
screened arm reads the assigned field in position two. A truthy old
field skips evaluation and storage. Otherwise the RHS must return and
the receiver must be mutable at the write. Check mutability after the
RHS, as shown by freezeDuring. The stored field distinguishes undefined
from present nil. The observation includes RHS entry, frozen failure,
field state and the argument packet at parent entry.

[Replay](../../verification/metrics/super_or_write_test.rb) matched 75
synthetic paths. 42 entered the parent, 24 reached a frozen write and
nine raised in the RHS before the write. Assume normal packet construction
and parent lookup. Supply the RHS outcome and write-time frozen flag.
The model excludes other mutations, exception details and effects after
entry. Equal observations on a frozen write do not imply equivalent RHS
effects. No target or generated RBS credit.

### State left behind by a failing RHS

[SuperEffects.residual](../../verification/lean/SuperEffects.lean) models
an RHS as a finite sequence of writes to another field, receiver freezes
and explicit failure. On normal parent entry the packet uses the current
first field and the assigned value. On failure the assignment target
retains its original presence and value. The RHS cannot itself write the
target in this fragment.

SuperEffects.edit compares two writes followed by an explicit failure
or a freeze before the outer assignment. For an initially mutable receiver
and a falsy or absent target the exit class agrees, but the observed states
agree exactly when the written values agree. Comparing only exceptions
misses the state visible to a rescuing caller.

[Replay](../../verification/metrics/super_effects_test.rb) covered 168
synthetic runs including empty sequences and all one- and two-step sequences
over two values, freeze and failure. 63 reached the parent, 63 raised
FrozenError and 42 raised ArgumentError. In 12 failed runs the first field
changed. The model stops at parent entry or failure. It excludes arbitrary
callbacks, alias mutation, exception details and rescue handling. No
application or RBS credit.

### When a rescue exposes an earlier write

[SuperRescue.changed](../../verification/lean/SuperRescue.lean) compares
two writes to a second field followed by an explicit failure or a freeze
before the outer assignment. A caller reads the second field on a matched
exception. Its observation differs exactly when the original target is
falsy or undefined, the receiver starts mutable, the handler matches
the subsequent error and the observation distinguishes the two writes.
An already frozen receiver fails at the first write and exposes neither
replacement. Uncaught errors remain separate from returned nil.

[Replay](../../verification/metrics/super_rescue_test.rb) matched 320
synthetic Ruby outcomes with Lean across four handlers. Of 480 unordered
write comparisons within fixed contexts, 72 changed the returned value
and 48 changed truthiness. Assume a parent returning the last element,
a direct reader, fixed exception matching and no intervening effects.
The caller observation excludes later state reads, ensure, backtraces
and retries. No application or generated signature credit.

### Can cleanup hide a return difference while preserving a state difference?

[SuperEnsure.changed](../../verification/lean/SuperEnsure.lean) adds a
fixed write to the second field in an outer ensure. On a mutable object
the pending result survives, even if the cleanup computes another value.
On a frozen object the new FrozenError escapes the earlier handler. Thus
a return difference requires the explicit failure path and a matching
handler in addition to the falsy target, mutable start and distinct writes.
For identical incoming state, `visible` also characterizes when a change
to cleanup or the pending result changes the combined observation.

[Replay](../../verification/metrics/super_ensure_test.rb) checked both
fields, frozen status and outcome for 320 synthetic Ruby executions.
Across 480 pairs, 36 returned different values and 24 differed in
truthiness. Another 72 retained different field values despite the same
exception class. A diff that considers only the return or exception class
can therefore miss a later read through an alias. Keep the state dependency
until the object is known to be unobservable. Assume standard field writes
and the preceding rescue model. Exception identity, cause chains, arbitrary
cleanup and explicit returns from ensure remain outside this result.

### Does safe navigation in ensure preserve a pending exit?

[Screen](../../verification/metrics/ensure_shapes.rb) the four target roots
under app, lib and config/initializers. Lobsters, CodeTriage, Campfire and
Writebook yielded 4/168, 1/103, 9/213 and 0/133 ensure clauses per files
scanned respectively. Eleven bodies were single calls. Two used a local
`&.close` without arguments or block. These are syntax candidates only.

[EnsureSend.edit and pending](../../verification/lean/EnsureSend.lean)
compare final state and return value or error. Changing a direct send to
safe navigation changes this pair exactly for nil when dispatch would
change state or raise an error distinct from the pending exit. False still
dispatches. A difference in pending exits survives exactly when cleanup
is skipped or completes normally, given identical receiver, input state
and dispatch independent of the pending exit. A normal cleanup result
never supplies the enclosing return type.

[Ruby replay](../../verification/metrics/ensure_send_test.rb) matched 16
outcomes including a write before raising. Two of eight edit pairs differed.
The observation tracks call count and exception class or return. A method
reading Ruby's current exception can violate dispatch independence. Require
lookup evidence and recheck overrides, refinements and effects before reuse.
Neither application dispatch nor exception identity, causes or nonlocal
control flow were checked. No verified method credit.

### Can cleanup certificates cross rescue boundaries?

[EnsureContext.reuse](../../verification/lean/EnsureContext.lean) relaxes
dispatch independence. Compare the cleanup's final state and optional
error at the actual receiver and input state in both exception contexts.
Equal effects suffice to reuse `EnsureSend.pending`, even if normal
cleanup values differ. An escaping exception shadows the ambient one
(`shadow`) when dispatch only sees the current exception and explicit
inputs. A normal or locally handled exit inherits the outer exception.

[Replay](../../verification/metrics/ensure_context_test.rb) checked 12
Ruby outcomes in Lean. Changing only the surrounding rescue context
changed recorded state in four of six pairs and converted two returns
to exceptions. The model observes exception class and one state cell.
Cause chains, identity and inspection of earlier frames require richer
evidence. A Prism scan found no direct `$!` reads in the same 617 files.
Indirect dependencies through library calls or implicit re-raise remain
possible. Invalidate on context changes unless effect agreement or a
skip is established. No application certificate follows from this scan.

### When can a re-raising handler be removed?

[BareRaise.transparent](../../verification/lean/BareRaise.lean) compares
a matched handler with immediate propagation. Include the guard in the
prefix. The observed state must be restored and the prefix must either
select the bare raise or itself throw the same observed error. Logging
before re-raising can violate the state condition. A skipped guard with
a normal return changes the exit. `ambient` characterizes the corresponding
ensure case where a normal body exposes the outer error or RuntimeError
fallback. Both rules assume standard Kernel dispatch, ordinary exception
context restoration and terminating prefixes without nonlocal jumps.

[Replay and optional target scan](../../verification/metrics/bare_raise_test.rb)
matched 12 rescue and four ensure outcomes, checking caught object identity
on re-raise and a log count. Across 617 files the six implicit receiver
zero-argument raise calls were in rescue bodies. Four were direct tails
and two guarded. These are syntactic counts only. A guarded continuation
may itself raise and needs its own proof. Require lookup, effect and
continuation evidence before removing a handler. Neither backtraces nor
application behavior were certified.

### Which value survives a guarded re-raise?

[RaiseGuard.returns and removal](../../verification/lean/RaiseGuard.lean)
compose Ruby truthiness with BareRaise.transparent. A terminal
`raise if test` returns nil on a falsy test. A `raise unless test`
followed by false returns false on a truthy test. Keep both literals
distinct for nil tests and safe navigation. Neither contributes a normal
value if the predicate raises. Removing the handler requires the original
error and unchanged observed state, including any guard effects.

[Scan and replay](../../verification/metrics/raise_guard_test.rb) found
one of each guarded form in the four targets. Three direct tails followed
a single call and one had a longer prefix. All four require separate
effect evidence. Twenty synthetic outcomes matched Lean, including four
nil, four false, eight original exceptions and four predicate failures.
Assume matched rescue, standard raise lookup, a terminating predicate
without nonlocal exits and a literal continuation. The scan establishes
syntax only. Predicate reachability, effects, enclosing method returns
and generated RBS remain open.

### Does a guard literal reach the enclosing method?

[RaiseBoundary.direct](../../verification/lean/RaiseBoundary.lean)
restricts the normal matched exit of the direct unless handler to false.
The other candidate is inside an each block nested in another block.
Under standard Array iteration and nonlocal return, a skipped re-raise
continues iteration. The block's nil never by itself establishes a nil
method return. `origin` requires a successful attempt for a nonlocal
return, including a nil one. `last` excludes exhaustion if the final
attempt succeeds or re-raises. Empty input still exhausts. The guard
compares values, so duplicates may cause an earlier re-raise.

[Replay](../../verification/metrics/raise_boundary_test.rb) matched 85
synthetic arrays of length zero through three. At 131e4024, copying
the two Prism DefNode slices into separate plain classes in one probe
with types_from_bodies enabled and running sigfactory init and rbs
produced bool for the direct case and untyped for the nested one.
The direct literal fits bool. A previously prepared controller snapshot
instead had untyped. The isolated run omits framework facts and owner
lookup. Neither result certifies the whole method. Require the success
path, dispatch, iteration and wrapper contracts, exception mapping and
a fresh full application generation before assigning credit.

### When does a wrapper see normal completion of each?

[EachWrapper.exhaustion and edit](../../verification/lean/EachWrapper.lean)
derive the final guard from a stable finite list. If the last attempt
enters rescue, require its element to compare equal to itself. No such
premise is needed for earlier elements. Under that condition iteration
exhausts exactly on empty input. Changing only what the wrapper returns
on ordinary completion is visible exactly on empty input when the two
completion observations differ. A nonlocal return bypasses this edit.
The model uses stable per-key attempts and comparisons, standard Array
iteration, and distinguishes the original array from attempt values.

[Replay](../../verification/metrics/each_wrapper_test.rb) matched 624
outcomes on Ruby 3.4.10 and timeout 0.4.3 at zero and ten seconds without
expiry or a fiber scheduler. Ordinary completion preserved array identity.
Replacing that value with a sentinel changed two empty cases and 14
nonempty cases in 312 pairs. The latter include a final rescued NaN,
whose self-comparison is false. Nonemptiness alone cannot exclude the
array from a return type. Check the final comparison, lookup and producer
before narrowing. Timeout implementation, interrupts, cleanup failures
and actual application input constraints remain outside the proof.

### Which producer evidence survives an alias write?

[NonemptyProducer.reuse](../../verification/lean/NonemptyProducer.lean)
composes an empty-array rejection with EachWrapper.edit. A successful
producer supplies a nonempty snapshot. Retaining the same last key
through the start of iteration suffices to reuse its comparison premise
under stable key semantics. Only the two ordinary-completion edits on
the **same current snapshot** are compared. Changing earlier elements
can still change which attempt succeeds. Reject mutation during iteration
and recheck equality dispatch and element state even for the same object.

[Replay and syntax scan](../../verification/metrics/nonempty_producer_test.rb)
found one matching if/else expression across the four targets. The replay
checked 15 producer inputs and 56 pairs of wrapper executions. All 36
last-preserving cases hid the edit. Clearing through an alias exposed it
in 14 cases. Six changed-last cases still hid it, so lost evidence means
recheck. Assume ordinary Array empty? and raise, and verify separately
that the expression reaches method exit. The scan proves neither runtime
class nor lookup, equality stability or application coverage.

### Can an unknown sibling invalidate a literal keyword?

[SiblingEntry.literal](../../verification/lean/SiblingEntry.lean)
allows arbitrary values per unknown label in a plain symbol packet.
If filtering by the requested key gives exactly one known token, lookup
returns that token. Require distinct labels, no computed keys or spreads,
a faithful site and literal encoding, and successful binding to the
intended target after argument effects. A sibling may abort evaluation
or change dispatch. Never infer overload selection from this result.

`entry` reuses KeywordFields.principal as a field aggregation model.
Require a nonempty complete set of calls and correspondence between
each observed field and its realized packet. KeywordFields models a
packed hash. The bridge to named Ruby formals is an obligation, as are
AST extraction, lookup and all-caller coverage. Recheck after default
evaluation or any parameter assignment. A single line and selector
cannot generally identify one site.

[Replay](../../verification/metrics/sibling_entry_test.rb) checked 14
explicit calls in both orders. A default assigning nil to an earlier
parameter and a spread overwriting its label both defeated propagation
to the body. No generated RBS or coverage claim.

### Does an independent literal reach a named formal?

[SiblingFormal.retained](../../verification/lean/SiblingFormal.lean)
connects SiblingEntry.literal to Defaults.bindArgs. Successful binding
excludes unknown keys in this restricted binder, so declaration of the
selected key follows from acceptance and its unique known token.
Projection into formal order preserves that token even for an optional
keyword with a different default. Explicit nil is a supplied value.

[Replay](../../verification/metrics/sibling_formal_test.rb) compared
540 Ruby calls against the binder. All 108 accepted projections and
432 rejections agreed. Ruby splats here transport concrete arrays and
hashes for the test. Extraction of source splats is outside the theorem.
The model assumes fixed positional arity bounds, named keywords and
constant defaults. A keyword rest can absorb an undeclared key.
Reject that extension, positional hash conversion, effectful defaults
and post-binding assignments without independent evidence. Caller
coverage and dispatch still gate any inference for a generated method.

### Which lookup changes invalidate the array proof?

[ArrayDispatch.exact](../../verification/lean/ArrayDispatch.lean) checks
four reviewed definition IDs for empty?, each, last and element equality.
Acceptance is equivalent to every completion of each supplied partial
path resolving to its designated ID. An unknown prefix blocks reuse.
An unknown suffix after a hit is harmless. The conditional theorem
`guarded` connects these lookup facts to NonemptyProducer.reuse given
separate semantic bridges. Dispatch alone does not prove nonemptiness,
absence of mutation or reflexivity. Require fresh evidence for each
distinct receiver and call context, including heterogeneous elements.

[Replay](../../verification/metrics/array_dispatch_test.rb) accepted
three inherited baselines and rejected 45 override combinations across
singleton methods, subclasses and prepend, plus four unknown prefixes.
Ruby 3.4.10 can report unequal Method objects if singleton_class is
materialized between captures even with the same owner and definition.
Capture both in one stable context. This fixture trusts public reflection
and the initial methods, excludes refinements and concurrent changes,
and does not certify application lookup or count generated methods.

### Which equality sends must a mixed array recheck?

[ArrayReach.exact and stable](../../verification/lean/ArrayReach.lean)
check a separate expected definition for each reached comparison.
A successful attempt returns without comparing. A truthy comparison
re-raises and stops the scan. On a fixed attempt sequence, agreement
on the original comparison prefix suffices to preserve both the visit
sequence and RaiseBoundary outcome, even if later answers differ.

[Replay](../../verification/metrics/array_reach_test.rb) checked 40
synthetic sequences and 68 single-receiver overrides that invert the
answer. All 32 unvisited edits preserved the log and outcome. All 36
visited edits changed at least one in this fixture. Other overrides can
preserve results. A failed lookup check means revalidate. The fixture
supplies synthetic definition IDs and compares Ruby traces.

Retain the right operand and its dependencies even when its own turn
is unreachable. A reached method may inspect it or delegate to it.
Require separate evidence for comparison behavior, stable attempts,
noninterference and termination. A sample trace alone cannot exclude
other inputs or certify application dispatch.

### Can an unvisited right operand affect String equality?

[DelegateEquality.flip and reuse](../../verification/lean/DelegateEquality.lean)
distinguish direct String comparison from a foreign operand advertising
to_str. For fixed advertisement, changing a foreign reply flips the
answer exactly when delegation is enabled and truthiness changes.
Agreement on answers and delegation flags at reached comparisons
preserves the indexed delegation log and loop exit for fixed attempts.

[Ruby 3.4.10 replay](../../verification/metrics/delegate_equality_test.rb)
matched 32 fixtures for answer, delegation and exit. Twelve delegated,
including dynamic advertisement. The conversion itself never ran.
A private conversion with standard reflection did not trigger delegation.
The same left implementation can thus gain a right-side dependency
when respond_to? or respond_to_missing? changes. Recheck advertisement,
then the right implementation and reply when enabled, even if the loop
never attempts that element. Treat raised errors and effects separately.
The model takes native String equality and advertisement as inputs,
assumes normal comparison completion and omits reflection side effects.
It does not certify MRI internals or application reachability.

### Can a comparison replace the error being handled?

[DelegateError.replaced and masked](../../verification/lean/DelegateError.lean)
compose the foreign String comparison with a guarded re-raise. A distinct
error escapes exactly when the advertisement probe raises it or a positive
probe reaches a reply that raises it. A negative or failing probe masks
the reply. Keep identity tokens separate from exception classes. The model
observes entry to the right comparison and the exit token or continuation.
It assumes standard dispatch and supplied callback outcomes.

[Replay](../../verification/metrics/delegate_error_test.rb) matched 48
Ruby outcomes. Sixteen continued, 18 propagated the original object,
12 replaced it during reflection and two during delegated equality.
Seven replacements shared the original class. All 14 fresh exceptions
had the original as cause in this fixture. Cause linkage was tested in
Ruby only. Existing causes, explicit cause options, backtraces and other
callback effects remain outside this proof. No application credit.

### Does explicit nil clear a replacement's cause?

[DirectCause.suppress](../../verification/lean/DirectCause.lean)
composes DelegateError.replaced with a direct cause update. The observer
sees the exit identity and the target exception's cause through an alias.
Changing omission to explicit nil is visible exactly when the probe or
reached delegate raises the distinct target and it has no prior cause.
Explicit nil suppresses automatic attachment but preserves an existing
cause in the tested runtime.

[Ruby 3.4.10 replay](../../verification/metrics/direct_cause_test.rb)
matched 60 observations. Six of 20 omission versus nil pairs changed.
Assume standard raise with mutable plain exceptions, no message override,
acyclic distinct causes and no other writes. The update rule is a model
validated by examples. MRI internals and deeper chains remain open.
A Prism screen of 617 files found 162 implicit-receiver raise calls
with arguments and no explicit literal cause label in the final keyword
packet. Dynamic packets and runtime lookup remain unchecked. No method
or change coverage credit.

### Does removing explicit exception construction preserve a caller?

[RaiseFactory.edit](../../verification/lean/RaiseFactory.lean)
characterizes message visibility for a fixed exception kind. Uncaught
errors expose kind and message. A selected handler exposes its index
and optionally the message. The conditional rewrite lemma requires
agreement between class exception and new on the supplied message,
and identity of the instance exception hook on the constructed error.
These are semantic obligations. A class name alone establishes neither.

[Screen and replay](../../verification/metrics/raise_factory_test.rb)
found 45 constant-plus-string raises and 17 explicit new calls with one
string among 162 argument-bearing implicit raises. Strings include
interpolation. Four of eight synthetic caller comparisons changed.
Overriding new or class exception changed the observed message. An
instance exception override changed the selected rescue to an escape.
Lean checked caller projections from supplied hook results against Ruby.
No runtime hook extraction, message evaluation effects, identity, cause,
backtrace or whole-application equivalence is claimed.

### Which errors distinguish adjacent rescue clauses?

[RescueOrder.swap](../../verification/lean/RescueOrder.lean) proves an
exact condition for a fixed error kind. Earlier clauses must all miss,
both swapped clauses must match, and their observed outputs must differ.
The suffix is arbitrary. Use stable handler identities for selection or
caller-visible tokens for projected results. With handler identities,
`message` connects the ordered selection to RaiseFactory.edit.

[Replay and scan](../../verification/metrics/rescue_order_test.rb) found
129 Prism BeginNodes with rescue clauses in 617 files. Eleven had multiple
clauses, up to seven. Modifier rescues are outside this count. Ruby agreed
on 360 outcomes, with 10 of 180 adjacent swaps changing the observed
result. The replay supplies pure class membership from is_a?. A separate
counterexample overrides Module#=== on two objects. Swapping preserved
the return but removed a log entry. Check evaluation effects, lookup,
exceptions and handler behavior before using this projection. No
application swap is certified.

### Can a matcher swap be checked locally with effects?

[RescueEffects.contextual](../../verification/lean/RescueEffects.lean)
characterizes equality in every prefix and suffix by equality of the
two orders alone on every incoming state. Compare both final state and
the decision to continue, select a handler or propagate a matcher error.
The second matcher sees the first one's writes only on a miss.
`pureSelection` recovers RescueOrder for unchanged state and total tests.

[Replay](../../verification/metrics/rescue_effects_test.rb) compared 256
Ruby outcomes including state-dependent matches and replacement errors.
Of 128 swaps, 39 preserved both observations, 30 changed only the log,
17 changed only the decision and 42 changed both. Retain earlier writes
in the proof context even when the earlier handler does not run.
Assume deterministic terminating matchers and a state carrying all
relevant effects. The fixture observes a log and identity tokens for
errors and handlers. Handler bodies, backtraces, nonlocal control and
exhaustive state coverage in applications remain open.

### Can class declarations rule out overlapping handlers?

[RescueSiblings.preserve](../../verification/lean/RescueSiblings.lean)
derives disjointness for distinct classes with the same direct parent.
In an acyclic single-inheritance class path, the parent sequence is its
tail followed by the root marker, hence has no duplicates. Two siblings
cannot both occur. RescueOrder then preserves selection under adjacent
exchange for any surrounding pure clauses.

[Scan and replay](../../verification/metrics/rescue_siblings_test.rb)
found 22 adjacent pairs in 11 chains. Six pairs in one chain had distinct
simple names with top-level StandardError subclass declarations in the
same file. Three involved splats and 13 were outside this narrow screen.
Eight synthetic Ruby selections matched Lean including a descendant and
a fallback. The six candidates still require lexical constant resolution,
distinct runtime identities, actual superclass links, pure class matching
and effect-free constant access. Modules, rebinding, autoload and custom
=== invalidate this shortcut. No application swap certified.

### Which missing constant bindings matter to rescue order?

[RescueLookup.reuse](../../verification/lean/RescueLookup.lean)
combines ConstantSnapshot.stable with RescueSiblings.preserve. Record
every absent slot before the first hit on each supplied lookup path
and the winning binding. If these dependencies are unchanged and the
resolved identities are distinct siblings under the same class evidence,
selection survives the swap. Recompute on path changes, including new
ancestors. Unknown slots cannot be encoded as known absences.

[Replay](../../verification/metrics/rescue_lookup_test.rb) varied one
constant in the nested class, lexical module and superclass. In 27 Ruby
configurations lookup agreed with Lean. Fourteen preserved selection
and 13 aliased the other exception class and changed selection for a
witness. A name screen over the candidate target's 168 files found
seven class nodes and 21 constant reads for seven names. This screen
cannot rule out dynamic definitions. Require stable identity encoding,
correct lexical paths, class links and side-effect-free constant and
matcher resolution. The six application pairs remain conditional.

### Is a fresh checker local invisible to a block consumer?

[TailFrame.safe and visible](../../verification/lean/TailFrame.lean)
model evaluating an expression in a frame extended by a nil local,
then writing and returning a normal result. If all observable evaluation
depends only on slots excluding that key, state and exit are preserved.
An observer of slot presence distinguishes even a fresh name. Require
stable parsing and non-observation throughout the method, including
earlier expressions, defaults and transitive block consumers. Escaping
closures that can read the slot after assignment are outside this model.

Pass the [audit](../../verification/metrics/generic_tail_frame.rb)
the path to generic_tails.rb from 76ad0140 and four target roots.
Prism 1.9 compared 237 rewrites across 516 app/lib files. All matched
prefix statements, added local, write/read depths and RHS structure
after clearing only the original root NEWLINE flag. Omitted keyword
reads and adjacent inequality controls passed. A helper reading
`b.binding.local_variables` from the passed block observed [] versus
[:v] despite the same structural result. This is a checker-only
transformation. The experiment does not establish contextual typing,
runtime equivalence of the full method or an incorrect emitted RBS.

### How can a booted process screen rescue siblings?

Require [rescue_runtime.rb](../../verification/metrics/rescue_runtime.rb)
before boot to capture Module#===. After eager loading in a quiescent
process call `RescueRuntime.capture(absolute_file, owner_class, :method)`
and serialize with JSON.generate. Record the application revision beside
the report. Schema 1 includes a source digest, Ruby build, method locator,
ordered rows and adjacent pair decisions. Object IDs are process-local.
A collected report can contain rejected or unconfirmed pairs. A missing
report is unmeasured. Capture errors are unconfirmed. Candidates are
runtime screens only and must never count as verified methods or edits.

Scope is one top-level class, one instance method and one multi-rescue
chain of simple names. Require direct root resolution, distinct direct
StandardError subclasses and the captured matcher. Assume trusted
reflection, matching loaded source, ordinary lexical scope, no refinements
and no concurrent loading. Recapture after any reload or binding change.
[Eight controls](../../verification/metrics/rescue_runtime_test.rb)
cover inheritance shadow, pending autoload without triggering it, missing
bindings, alias, changed parent, matcher override, missing site and a
baseline. Lean replay covers the baseline and alias projection only.
The target parsed as seven labels. Booted target evidence is pending.

### Can the runtime pair decisions be independently replayed?

Run `bundle exec ruby verification/metrics/rescue_replay.rb REPORT SOURCE OWNER METHOD`
on a schema 1 capture and its matching source. The Ruby bridge checks
the digest, site, label order, counts and field types. It only inserts
validated numbers, booleans and fixed alternatives into Lean.
[RescueReplay](../../verification/lean/RescueReplay.lean) recomputes
every adjacent decision. The count theorem covers empty and singleton
inputs too. Given truthful parent facts and a valid class chain, a
candidate has both standard flags and preserves pure handler selection.
Flags do not prove standard dispatch or reflection accuracy.

A missing artifact is unmeasured. A capture failure returns exit 2.
Invalid evidence or Lean disagreement fails the command. Exit 0 reports
the tally including rejected and unconfirmed pairs. Never count a
successful replay as a verified edit. Independently pin the app revision,
capture environment and loaded code. The source digest alone cannot
establish that the process loaded this file or authenticate a report.

[Controls](../../verification/metrics/rescue_runtime_test.rb) replayed
all seven collected synthetic reports, checked a missing site, rejected
six malformed or stale inputs and detected a flipped decision.

### Can the loaded rescue body differ at the same source location?

Schema 2 supersedes schema 1 for [capture](../../verification/metrics/rescue_runtime.rb)
and [replay](../../verification/metrics/rescue_replay.rb). Recapture old
reports. In one MRI process, compile the trusted source without executing
it and compare the serialized instruction sequence arrays of the unique
direct method and the live method. Require the same file and original
selector. Recheck the source digest and method after observation. Missing
VM support or mismatched code leaves the capture unconfirmed. The report
contains a match flag only. Offline replay trusts the collector.

[Controls](../../verification/metrics/rescue_loaded_test.rb) detected an
edited rescue header with stale loaded code and a replacement using
the original filename and line number. A matching reload passed. The
runtime suite also rejected legacy reports. This is an experimental
MRI check. Compiler options and paths may cause conservative misses.
Matching bytecode cannot pin a lexical environment, the objects behind
constants, all compiler metadata or later changes. Require trusted
compilation, a stable process and the existing independent lookup checks.

### Can identical instructions run under a different lexical scope?

Yes. [Replay](../../verification/metrics/rescue_lexical_test.rb) loaded
the same class through a wrapper module binding two different names to
one error class. Selection changed from handler 2 to handler 1 while
schema 2 still reported a candidate. Treat schema 2 as diagnostic only.
The replay CLI now requires schema 3. The Lean pair projection is unchanged.

Require [rescue_lexical.rb](../../verification/metrics/rescue_lexical.rb)
before loading a trusted target. Create a fresh
`pin = RescueRuntime::Lexical.new(file, owner_name, selector_symbol)`,
wrap the load in `pin.during_load { ... }`, then use `pin.capture(owner)`.
The probe checks one class entry and exit with only the owner in
Module.nesting, a new method instruction object at exit and that same
object at capture. Missing observation, wrapped load and stale pin were
rejected. A fresh ordinary reload passed.

This screen trusts MRI tracing, reflection and ordinary direct method
definition during the observed body. It does not establish method origin
under arbitrary hooks, dynamic installation, refinements or concurrency.
The collector still requires independent process and revision evidence.

### Can a class body restore a method with foreign lexical scope?

[Regression](../../verification/metrics/rescue_origin_test.rb) saved an
UnboundMethod from a wrapped load, removed it, loaded the file normally
and restored the saved definition inside the class body. The earlier
entry/exit checks passed and serialized instructions matched, yet the
selected handler changed from 2 to 1.

[Lexical capture](../../verification/metrics/rescue_lexical.rb) now
requires the live instruction object to be the unique matching direct
method child of the target class in the observed script_compiled event.
The control passed and the restored method was unconfirmed. Schema 3
requires origin=compiled_child. Recapture earlier reports. A missing
compilation event, including possible cache hits, leaves provenance
unconfirmed. Use a fresh process without a bytecode cache. This MRI
observation depends on faithful tracing and stable objects. Offline
replay trusts the origin flag. It does not prove the compiler correct
or exclude all changes to the enclosing environment.

### How often can a direct method be paired with its compiled child?

[MethodOrigin](../../verification/metrics/method_origin.rb) aligns
Prism definitions with direct MRI children by scope kind, terminal name,
scope line, selector and definition line. With the same pre-load watcher,
`pin.origin(owner)` checks provenance independently of rescue syntax.
A qualified declaration has one lexical scope here. Nested declarations
need a separate nesting model. Rescue capture retains its narrower rules.

Across 617 files, 2,071 of 2,541 explicit def nodes had a unique static
match within their file. This includes 1,078 simple class, 576 qualified
class, 263 simple module and 154 qualified module definitions.
Lobsters contributed 666/797, CodeTriage 203/322, Campfire 753/874 and
Writebook 449/548. Explicit receivers accounted for 163 exclusions and
other contexts for 307. These numbers exclude dynamic definitions and
do not measure runtime matches, RBS coverage or certified methods.

[Replay](../../verification/metrics/method_origin_test.rb) checked five
definitions including two same-leaf owners, then rejected a wrong owner,
a replaced method and a changed file. Require trusted MRI and source,
quiescent loading and no unobserved changes. Provenance says nothing
about which receiver dispatches to the definition.

### Do direct self definitions need a separate origin?

Yes. Of 470 excluded definitions, 161 used direct self under a top-level
class or module, two had other explicit receiver contexts, and 307 lacked
a direct instance context. The last group includes 95 direct class <<
self contexts and 89 immediate class or module declarations inside a
module. Keep these separate because lexical nesting differs.

[MethodOrigin](../../verification/metrics/method_origin.rb) now keys sites
by side. Pass `side: :singleton` to the lexical watcher for direct self.
The lexical owner remains the class or module, while the method owner is
its singleton class. Instance-only rescue capture rejects this mode.
[Tests](../../verification/metrics/self_origin_test.rb) reject same-line
compiler ambiguity and invalidate a replaced singleton method without
invalidating its instance namesake.

Static matches rose to 2,232/2,541 across the same files, including
776/797 Lobsters, 229/322 CodeTriage, 770/874 Campfire and 457/548
Writebook. Only synthetic fixtures exercised live origin capture.
These are neither generated method counts nor formal coverage.

### Singleton body origins

Can a singleton method share the direct self definition rule? Both write
to the same table, so duplicate screening spans both forms. But a constant
read in a direct self definition and in a method under `class << self`
can return different values. Keep the lexical path even after resolving
the receiver. See [the differential fixture](../../verification/metrics/sclass_origin_test.rb).

On MRI 3.4.10 the singleton body emitted no class/end trace pair in our
probe. For a direct receiverless definition in that body, require a unique
definition-line observation with nesting [singleton class, outer owner],
inside the outer trace pair. Check the live method against the compiled
child under the singleton body and reject replacement even with equal
results. Missing observations remain unconfirmed. This assumes stable
source and trusted MRI tracing. Constant bindings and dispatch at the
caller still need separate checks. Rescue replay remains instance-only.

Static compiler matches rose from 2,232 to 2,327 of 2,541 definitions
across 617 files. Lobsters 776/797 and CodeTriage 229/322 were unchanged.
Campfire reached 804/874 (+34) and Writebook 518/548 (+61). These are
candidate origins only. Runtime checks used fixtures. No additional RBS
or behavioral proofs are counted.

### Controller render exits

[Lean](../../verification/lean/RenderExit.lean) · [standalone regression](../../verification/lean/render_exit_test.rb)
Run `ruby verification/lean/render_exit_test.rb` with Action Pack and Action View 8.1.4.1.

**What does a normal return guarantee?** In the modeled Rails chain the
assignment returns its RHS. The stored response can already be an Array
when Ruby returns a String. An exception gives no return sample.
Recheck effective dispatch through subclasses, mixins, prepends, renderer
order, option normalization and version changes. A prepend returning an
Array after super invalidates even a plain String call.

* Template, action or partial. RenderExit.template_normal requires every
  possible compiled exit to pass, including early returns and ensure.
  It covers direct forwarding with no winning renderer and no supplied
  buffer. A supplied buffer makes Template#render return nil. Check layouts,
  partial composition and surrounding renderers independently. A genuine
  OutputBuffer with standard conversion suffices. A syntactic buffer tail
  can return an Array after a helper or block replaces the binding.
  The local PlainTemplates.plain? predicate accepted the helper fixture.
  This tests one predicate, not the complete emission gate. Require effect
  evidence across calls. Recompute reachable files including external
  paths, variants and handlers after lookup changes. A computed setter
  can delegate to prepend_view_path even if its name differs.
* JSON. RenderExit.json_check extends FormatJson.obligation. Standard
  interpolation on a present callback produces String on normal return.
  A blank callback follows the ordinary path. Require genuine String
  bypass or effective to_json evidence including dependencies and encoder
  state. A truthy Array wins, false and nil require fallback checks.
  An application-wide absence of encoder definitions cannot certify this.
* Plain, HTML and body. Require normalized String values, standard escaping,
  no layout or interception and a checked fallback for nil. Streaming,
  inline, JS, XML, unknown renderer keys and open keyword sets remain
  outside this proposed rule. Recheck all possible overloads and all
  selected respond_to arms separately, including arms with no block.

**Status.** Lean checked the conditional model. Synthetic Rails checks
include real ERB files and a raising encoder. The mapping from Rails
to model inputs awaits evidence, including the locked alpha version
in two targets. No new gem rule, RBS correspondence or measured gain.
Next compare compiled exits against the actual template gate. Deferred
work includes invalidation across singleton lexical scope changes.

### Render gate replay

[Shop replay](../../verification/metrics/render_gate_test.rb) generates facts
and RBS in a disposable Rails fixture. Run with
`SIGFACTORY_FIXTURE=required bundle exec ruby verification/metrics/render_gate_test.rb`.
On the parent revision 1cf7a97e the global gate opened. The first render
overload accepted template and layout keywords and declared String.
A normal file returned a String, a helper replacing the output buffer
returned an Array under the same signature. The shipped contract explicitly
assumes helpers restore the buffer. This demonstrates the cost of that
assumption. The replay checks the emitted overload shape and actual values.
It leaves overload selection by a downstream checker open. Revisit this
snapshot test if the gate begins checking helper effects.

[Static inventory](../../verification/metrics/render_inventory.rb) takes
application roots. Host Action View 8.1.4.1 screens files in app/views and
checks veto counts against moved? without loading target code.

| Target revision | Computed send veto files | Named veto files | Accepted views | Refused | Unregistered |
|---|---:|---:|---:|---:|---:|
| Lobsters 264d589 | 0 | 0 | 132 | 1 | 0 |
| CodeTriage b1041cb | 0 | 1 | 15 | 0 | 31 |
| Campfire 8a58768 | 2 | 0 | 108 | 1 | 9 |
| Writebook 45422f2 | 3 | 0 | 87 | 0 | 14 |

Only Writebook combines computed-only vetoes with no refused registered
views. Prioritize proving the effects of those sends. Unregistered files
need target-specific handlers. Actual boot paths, handlers, gem versions,
subclass lookup and helper effects are still open. No slot gain inferred.

### Dynamic controller writes and template lookup

[RenderIvar.dynamic_write](../../verification/lean/RenderIvar.lean) uses
CoreRuby.State.writeIvar. A finite overapproximation of possible names
disjoint from watched keys preserves every watched reference on every
object, provided evaluation up to the primitive already preserved those
references. This does not freeze the objects they point to. A resolver
mutated in place needs a separate effect check.

[Standalone replay](../../verification/lean/render_ivar_test.rb) checks
four candidate names from one controller hierarchy with default host
inflections against three watched keys. A changed inflection can produce
a watched name. A nested argument write can also invalidate the result.
Require closed receiver enumeration, pinned naming methods and inflections,
standard primitive dispatch and independent argument effects. Invalidate
on changes to any of these or to the protected set.

The three computed veto files in the Writebook inventory split into a
controller write, an association-dependent send and a test. The first is
a candidate only. The second needs effective dispatch and effect evidence
for every allowed selector. Excluding the third needs load-set evidence.
No target boot, generated type change or measured gain follows yet.

### Reflection before a computed send

[RenderReflection.guarded](../../verification/lean/RenderReflection.lean)
uses SendLookup.precise and PartialLookup.sound. Collect every suffix of
a matching prefixed association key for each possible receiver. Require
primitive public_send and a known approved effective public method for
each suffix. If the tested name survives to dispatch, the actual selector
belongs to that list and lookup resolves to an approved implementation.
A hole before a winner or a newly reachable unclassified suffix blocks reuse.

[Active Record replay](../../verification/lean/render_reflection_test.rb)
compares reflected keys and UnboundMethod identities in four synthetic
classes and checks generated examples in Lean. The baseline passes.
A prepend changes the getter without changing the association. A wrapper
changes dispatch. A subclass adds an unchecked suffix. All three fail
closed. A missing association skips the send.

The fixture encodes effective methods as single slots. Receiver coverage,
reflection completeness, stable String or Symbol conversion, visibility,
dispatch snapshots, effect certificates and their extraction remain
trusted. Recheck on reload or mutation. A matching reflection alone
cannot discharge the template lookup veto. No real target acceptance
or new RBS slot is claimed.

### Helper restoration across rescued exceptions

[RenderBuffer.normal](../../verification/lean/RenderBuffer.lean) composes
with RenderExit.template_check. For a buffer tail, a checked sequence of
effects preserves the entry binding through both normal and exceptional
exits. The restore constructor requires an unconditional non-raising
restoration of the saved binding. An ensure keyword alone cannot establish
that premise. The model omits buffer contents, nonlocal control and changes
to conversion methods. It does not establish behavioral equivalence.

[Three synthetic ERB cases](../../verification/lean/render_buffer_test.rb)
passed the same file predicate on Action View 8.1.4.1. A helper restoring
only on success gave String on success and Array after a rescued exception.
Restoring in ensure gave String after the same exception. Require separate
exceptional effects when a path can resume. Reject unknown helper effects
or retain the explicit assumption. Extraction is open.

[Inventory](../../verification/metrics/render_rescues.rb) found no rescue
keyword in 339 ERB bodies compiled by the host handler (128 Lobsters,
15 CodeTriage, 109 Campfire, 87 Writebook, no parse errors). This excludes
neither rescues inside helpers nor other handlers. Keep the regression
case and defer a dedicated rescue extractor. No change to emitted types.

### Negotiating respond_to before selection

[FormatNegotiation.normal](../../verification/lean/FormatNegotiation.lean)
connects parsed nonempty MIME priority lists to FormatOutput.normal.
An exact later priority can beat the any fallback. A wildcard request
uses the first registered key. A bare arm wins over later duplicates
and returns nil. Failed negotiation raises UnknownFormat in the fixture
and contributes no normal type.

[Standalone replay](../../verification/lean/format_output_test.rb) checks
81 ordered registration pairs against six Accept headers with Action Pack
8.1.4.1. Lean agreed on 423 normal tags and 63 failed negotiations.
Two further controls show a variant block returning a literal after
registration can yield nil or the selected phone handler result. Keep
variants outside the direct arm rule.

The theorem assumes complete direct registrations, fresh standard collector,
stable MIME identities and correct result tags. Rails parses the headers.
Setup exceptions, media conflicts and nonlocal control remain outside
this correspondence. The replay supplies the respond_to declaration.
It does not discharge dispatch for arbitrary collector calls or prove
generated RBS. The earlier instance_exec counterexample still applies.

### Cost of restricting collector registrations

[Registration inventory](../../verification/metrics/format_registration.rb)
uses the four revisions above, 516 tracked app/lib Ruby files, no parse
failures. All 49 instance definitions ending in an implicit respond_to
block passed FormatArms with placeholder call types and an assumed target.
This isolates registration syntax from actual Scarp evidence.

| Target | Terminal | HTML/JSON/any only | Additional with RSS or SVG | Custom | Other statement |
|---|---:|---:|---:|---:|---:|
| Lobsters | 28 | 13 | 14 | 0 | 1 |
| CodeTriage | 3 | 2 | 1 | 0 | 0 |
| Campfire | 3 | 2 | 0 | 1 | 0 |
| Writebook | 15 | 11 | 0 | 4 | 0 |

Require direct zero-argument registrations on the collector, no nested
collector use and no variant parameters. Include RSS and SVG when their
effective registration methods and MIME identities are pinned. This
retains 43/49 syntax candidates. Markdown and Turbo Stream require
target evidence. A name alone cannot rule out method replacement.

The [expanded replay](../../verification/lean/format_output_test.rb)
checks 225 ordered pairs against eight headers on Action Pack 8.1.4.1.
Lean matched 1,215 normal outcomes and 585 UnknownFormat exceptions.
The expanded keys are fixture inputs. The default reader is unchanged.
No target-specific dispatch, branch result or RBS gain is established.

### Direct registrations with Scarp evidence

[Replay](../../verification/metrics/format_scarp.rb) takes a clean target
and a matching generated project. It compares tracked app/lib Ruby bytes,
checks the existing signatures with Scarp, and applies FormatArms at
whole-file positions. Missing or duplicate calls, ambiguous declarations
and uncertainty flags cannot support a candidate. This is an isolated
rule replay, without sigfactory's additional source transformations.

* Lobsters 264d589, 139 files, generated signature digest 146ff058b3c2.
  Of 27 registrations, four untyped bodies yielded String from eight
  typed render calls. Another 22 were blocked by render and one by
  render plus another call.
* CodeTriage b1041cb, 70 files, digest e9421ba015ed. All three were
  blocked by render.
* The remaining 13 Campfire and Writebook candidates lack comparable
  full project snapshots here. Their results are unavailable.

These historical signature inputs have no verified generator provenance.
Replay checks current source correspondence, not data freshness, actual
dispatch, template safety, final emitted results or incremental KPI gains.
Recheck the four candidates after the helper gate changes.

### Where a JSON contract reaches the checker

[Placement replay](../../verification/metrics/format_placement.rb) uses
isolated copies of the historical Lobsters project above. The added
overloads are deliberately hypothetical diagnostics. Never count these
results as sound gains. Among 23 blocked definitions, 19 have an untyped
JSON argument and four have a Hash argument. Two of the 19 have a further
obstacle. CodeTriage has two String JSON arguments and one plain call.

| Lobsters diagnostic | Candidate bodies of 27 |
|---|---:|
| Existing signatures | 4 |
| Add JSON to Instrumentation only | 4 |
| Add JSON to 43 controller declarations | 25 |
| Restrict the latter overload to Hash with Symbol keys | 25 |

The last two runs each yielded 20 String and five other candidate types.
Even the restricted overload reached calls with untyped arguments.
An overload match alone cannot certify the encoder receiver. Require
independent input evidence or agreement of all possible outcomes,
including fallback. Recheck effective declarations after local overrides.
The four Hash cases still require implementation and encoder evidence.
The measurement concerns FormatArms replay only, without final emission.

### Independent JSON argument screen

[Paired replay](../../verification/metrics/format_input.rb) joins each
experimental FormatArms candidate to the original method and call spans.
Check the control argument type and syntax before taking any information
from the hypothetical overload. Require matching definition trees, unique
call records, stable receiver types and declaration names. For the literal
subset require implicit render with json and optional status keywords,
a Hash literal with only explicit Symbol keys and no splats.

Both local perturbations yielded the same breakdown of 21 newly typed
Lobsters bodies. Seventeen lacked a control input type. Four had both a
control Hash type with Symbol keys and literal syntax. These four can
advance to encoder checks. This evidence concerns outer shape only.
Argument evaluation can change dispatch, and matching declaration names
do not pin implementations. Require standard renderer and effective
to_json and encoder evidence as in FormatEncoder.hash_normal. This
diagnostic neither establishes full inference independence nor adds
verified methods. Recompute after source, signature or checker changes.

### A registered response block can run twice

[Standalone regression](../../verification/metrics/response_escape.rb)
runs with `ruby -I/path/to/checkout/lib verification/metrics/response_escape.rb [target]`.
On ab8099cd a synthetic Action Pack 8.1.4.1 controller registers a literal
HTML block, then reads the stored Proc through the collector and installs
it as a method on another object. Both objects receive the instance
variable write. The four closed-world name checks pass. With the controller
and HTML supplied as eligible, Workspace.variable_sets reports neither a
named nor a global veto. The registration prefix alone is insufficient.
This does not refute the stronger premise that the collector never escapes.

The experimental screen keeps only direct no-argument registrations
throughout the collector body, allows scalar ivar writes, rejects variant
parameters and rejects further collector reads inside handler bodies.
An unsupported suffix invalidates earlier handler exemptions. Six syntax
controls and the runtime case passed. This screen assumes standard effective
dispatch, no indirect binding access, no other Proc exposure and stable
controller identity. It is a regression experiment, not a sufficient proof.

On Lobsters 264d589 the same 139-file approximation (46 controller
headers, 37 formats) went from 110 to 109 followed blocks. Both totals
included 44 write occurrences with nested duplicates. Named veto keys
and global veto presence agreed. Boot facts and actual slot impact
require independent replay.

### Response block receiver identity

[ResponseSelf.direct](../../verification/lean/ResponseSelf.lean) uses
FormatSelection.covered with captured receiver IDs. A trace of ordinary
registrations and quiet steps from a fresh collector can only select
the controller as a direct write receiver. Bare registrations contribute
a conservative possible receiver. The model tracks possible receivers,
not the number of writes. The existing ControllerResponses result-kind
theorem alone does not imply this property.

[Six synthetic Rails traces](../../verification/lean/response_self_test.rb)
compare HTML and JSON selection under normal dispatch, a conditional
exception after writing, and a transferred Proc. The transferred HTML
block wrote on another object even when JSON won. Thus reasoning only
about the negotiated arm misses observable effects.

Require a controller-bound registration site, a fresh standard collector,
effective registration and Proc invocation methods, and no hidden access
to the collector or stored blocks through the entire lifetime. Analyze
nested blocks independently. Reject a possible transfer even after the
last registration. The trace extraction and dispatch assumptions remain
open. This theorem cannot certify an AST guard by itself.

### Hidden collector access inside a registered arm

[ResponseCertificate.receiver](../../verification/lean/ResponseCertificate.lean)
connects whole-list acceptance to ResponseSelf.direct. Unsupported
statements and unclassified handler effects admit arbitrary continuations
in the model. A possible capture invalidates the list even after a valid
registration. This proof assumes the effect summary includes indirect
access, and that the actual trace belongs to the modeled relation.

The [extended experiment](../../verification/metrics/response_escape.rb)
also exercises a handler reading its collector through literal eval.
The collector name need not occur as a local read in the AST. Both
receivers were written on Action Pack 8.1.4.1, with no named or global
veto on ab8099cd. Screening explicit frame observers in addition to
the whole registration list rejected both fixtures and retained the
109-block, 44-write approximation above. Eight syntax controls passed.
The denylist cannot certify absence of indirect effects through arbitrary
callees. Unknown effects must remain explicit assumptions or be rejected.

### Minimum registration surface in the Lobsters replay

[Footprint replay](../../verification/metrics/response_footprint.rb)
uses the same header-based approximation on Lobsters 264d589 with
ab8099cd on Ruby's load path. Deduplication by file and AST start offset
reduces 44 nested counts to 22 distinct ivar write sites. The nearest
followed registration was HTML for 15, RSS for six and JSON for one.
Workspace.variable_sets returned 11 named vetoes without response tracking
and three with it. The full result matched before and after the experimental
whole-body and explicit observer checks.

Restricting every outer statement to direct HTML, JSON or RSS registrations
retained the identical 22 sites and complete result. HTML and JSON alone
retained 12 sites and removed three veto names. Rejecting every arm with
a nested block retained 16 sites and removed three names. A narrower
release can retain ordinary nested blocks under their own independent
write checks. Do not inherit the enclosing receiver proof into them.

These are static sensitivity counts, not verified sites or gains in typed
slots. Effective dispatch, hidden capture, boot facts and the final RBS
remain separate obligations.

### Response dispatch drift across boot

[ResponseBoot](../../verification/metrics/response_boot.rb) records a
trusted pre-initializer baseline in the same Ruby process. Compare
controller dispatch, collector construction, registration and response
methods, Proc call and three MIME identities. Missing evidence must block
reuse. [Disposable Shop test](../../verification/metrics/response_boot_test.rb)
ran with `SIGFACTORY_FIXTURE=required bundle exec ruby verification/metrics/response_boot_test.rb`.
The normal boot matched. Eight isolated changes including same-owner
replacement, prepend, visibility and MIME removal invalidated the check.

A singleton override on one collector passed the class screen. Observing
the actual objects detected that override and a controller singleton
override. A fresh probe instance cannot establish the live receiver fact.
The optional singleton check may materialize a singleton class. Use it
only in a controlled observation. Neither screen proves the baseline,
absence of intervening mutations, lexical refinement behavior or block
confinement. Loading Action Pack early may affect initialization order.
No target boot or generated signature change is claimed.

### Generic tail observer screen

[Observer replay](../../verification/metrics/tail_observers.rb) takes a
trusted generic_tails.rb path followed by target roots. On c84c285c all
237 eligible definitions still passed the separate generic_tail_frame.rb
AST comparison. A computed call to local_variables in a map block exposed
the inserted local. A returned Proc also exposed the new slot through
its binding after the method exited, even though calling the Proc returned
the same value. Its slot referred to the Proc itself. TailFrame.safe
requires independence over escaping observers as well as immediate reads.

A conservative syntactic screen for reflection and explicit closure
construction flagged two of 74 Lobsters, one of 12 CodeTriage, two of
101 Campfire and one of 50 Writebook definitions. The remaining 231 are
candidates only. An ordinary callee can capture a supplied block or
inspect its binding without any such token in the caller. Require a
separate callee guarantee or decline the transformation. The original
application executes unmodified code. These are counterexamples to
rewrite equivalence, without a demonstrated RBS error or measured gain.

### A single block boundary in generic tails

[TailCallee.rewrite](../../verification/lean/TailCallee.lean) factors
TailFrame.safe into independent obligations for preparation and block
evaluation. The callee receives an effectful function and can invoke it
repeatedly or skip it. For a fresh local outside both read sets, the
modeled result and state agree, including exceptional outcomes. The
function interface excludes direct inspection or escape of the Ruby
frame. Mapping actual dispatch and read sets to this model is still open.

[Replay](../../verification/metrics/tail_observers.rb) on c84c285c
found 134 of 231 unflagged definitions without a second literal block
or explicit block argument. Fourteen ended in tap (Lobsters 1,
CodeTriage 0, Campfire 5, Writebook 8). Ordinary tap returned the same
receiver. A singleton replacement reading the block binding returned
false before the rewrite and true after it. A selector allowlist would
admit both. Require effective dispatch after evaluating the receiver,
check prefix and body effects, and validate checker inference separately.
Counts are syntax opportunities only. No measured slot gain is attributed.

### Can a reflective call exclude a private target by arity?

[SelectorRelay](../../verification/lean/SelectorRelay.lean) composes PrimitiveSend
with repeated positional dispatch. Given complete paths, pinned primitives,
ordinary binding and no keywords or argument synthesis, the final arguments
are a suffix of the initial tail. An empty tail stays empty. Exact outer
arity fails for `public_send(:send, :keep, "s")` where keep takes one argument.
Visibility must be checked at each hop. Invalidate on lookup changes, unknown
forwarding or callable escape. For example, `method(:keep)` takes no payload
but the returned Method can receive one later. Mark that route unknown.
[Runtime controls](../../verification/lean/selector_relay_test.rb) exercise both
cases. Path extraction, alias tracking, gem integration and RBS impact remain
unchecked. Measure the corrected rule separately from direct zero-tail pruning.

### Which effects survive a failed class_eval?

[EvalPrefix.bounded](../../verification/lean/EvalPrefix.lean) uses DispatchEffects
to check every possible installation prefix against one write hazard. Include the
hook for the last installed method even when it raises. A synthetic inherited
method_added writes twice and raises on the second definition, leaving two
methods installed. Missing hook summaries fail closed.

[Static probe](../../verification/metrics/eval_prefix.rb) on the Writebook
markdown template with the supplied identifier body found seven substitutions,
three ordinary definitions, zero ivar nodes and six deferred calls. The probe
never runs application code. It does not establish input completeness or
callback safety. Require stable interpolation conversion and class_eval dispatch,
exact parsed definitions for every possible expansion, ordinary unwrapped
installation, and complete hook effects at each intermediate lookup state.
Recheck name collisions, redefinitions, later calls, default argument evaluation
and surrounding association macros separately. A bare ActiveRecord 8.1.4.1
Base resolves method_added to Module. Booted subclass lookup remains unknown.
No generated RBS gain measured.

To reproduce the Lean check, stage verification/lean/*.lean together with
Lookup.lean and PartialLookup.lean from verification/experiments/method_ast
in a temporary directory and run bin/lean-run --check on the staged EvalPrefix.lean.

### Can a boot observation distinguish a forwarding hook?

[EvalTrace](../../verification/metrics/eval_trace.rb) wraps a single isolated
load in observe. Supply a class name, source path suffix and class_eval call
line before loading. Check matches?(3) for a three-definition plan. A missing
trace, extra Ruby hook forwarding to super, or raising hook failed this screen
on synthetic subclasses with Active Record 8.1.4.1 and the Rails 439aad5ac9b0
source tree on Ruby 3.4.10. Run [controls](../../verification/metrics/eval_trace_test.rb)
with the desired framework libraries on the load path.

This observes event shape only. It cannot identify C callback arguments or
prove primitive identity, absence of other observers, correct receiver identity
across reloads, or exhaustive execution paths. Bind the source and plan separately.
Use a fresh process and one loading thread. The application boot remains unmeasured.

### Does an omitted boolean keyword stay omitted?

[BooleanEntry.direct](../../verification/lean/BooleanEntry.lean) applies NewBinding
to a single optional keyword with literal boolean default. A direct bare entry
uses that default, even if the checker cannot identify the host. This does
not assert entry. Transfer and exactEntry classify normalized forwarding paths
with preservation, omission and replacement of the payload. Explicit nil counts
as non-boolean. A [wrapper](../../verification/lean/boolean_entry_test.rb)
can supply a non-boolean default via implicit super.

On 3493cde1, run bin/probe --ref 3493cde1 -j2 with
[these cases](../../verification/metrics/boolean_entry_cases.rb) and separate
SIGFACTORY_PROBE_CACHE directories for SIGFACTORY_BOOLEAN_DEFAULTS=0 and 1.
Both checkers changed the direct identity result from untyped to bool and
withheld the prepend case in both modes. This tests generated results on
resolved calls. The unresolved call filter still requires unique source
identity, complete indirect caller coverage and stable lookup. Recheck on
new wrappers, method objects, reflective calls, callback registration or
changes to the keyword expression. No application gain established.

### Can comparison expose the current attribute store?

[CurrentCopy.frame and copyOnly](../../verification/lean/CurrentCopy.lean)
preserve the object ID at a fixed live store and key under a complete trace
of disjoint writes. Writes confined to a fresh copy suffice. Object contents
can still change. Invalidate on reset, replacement, missing callback effects,
changed duplication or reader dispatch, and untracked aliases.

[Runtime controls](../../verification/metrics/current_copy.rb) on Active Support
8.1.4.1 and Rails 439aad5ac9b0 show that a shallow copy shares nested values.
The standard attributes writer can install a hash whose singleton dup returns
itself. Hash comparison with a to_hash responder can then delegate equality
and expose that live store to clear. A reader origin alone is insufficient.
A local can also escape via binding.local_variable_get without a lexical read.

In a disposable process with the 52067536 lib on the load path, pass the four
target roots to the controls. Removing equality and inequality from READS
retained all nine candidate lines across 516 files (seven Lobsters, two
Writebook). This measures syntax only. The remaining whitelist and trace
completeness require separate review before activation.

### When may two calls share a read exemption?

[CurrentSite.retained](../../verification/lean/CurrentSite.lean) lifts the store
frame rule to a nonempty set of sites with nonempty trace inventories.
Every represented alternative must avoid the protected slot. A missing
trace inventory fails, while an explicit empty write trace can pass.
Completeness of both inventories and source alignment remain obligations.

At 52067536 the index skips calls with blocks and implicit receivers but the
consumer uses path and line. In a synthetic method, placing
`n.attributes[:x]; n.attributes { 1 }.clear` together qualifies the line.
Reject ambiguous sites before filtering syntax or use exact source spans.
A live Hash default proc can also clear the store on a missing string key.
Require ordinary dispatch and effect evidence even for literal indexing.

Run [the syntax audit](../../verification/metrics/current_site.rb) with that
revision's lib on the load path and the four target roots. Direct literal
string indexing kept seven of nine lines across 516 files. Two other shapes
were excluded. These counts establish neither Current receiver identity nor
a generated signature improvement.

### Do the seven literal reads reach a candidate reader?

Run [the relevance audit](../../verification/metrics/current_relevance.rb)
with 52067536 lib on the load path, a target source root, a saved project and
its Scarp JSON. A historical Lobsters project matched all 139 app/lib Ruby
files byte for byte. All seven lines joined to unique untyped attributes
calls with untyped receivers and no declaration. The facts-only Writer
(168 namespaces, empty declarations, no outlines or contracts) supplied
zero CurrentAttributes readers. Workspace skips the read screen when that
list is empty. A different target inventory failed the join.

Do not project seven type gains. Prioritize a full Writer run where a reader
actually exists. The report and facts provenance remain trusted inputs.
This replay cannot identify runtime receivers or measure a switch delta.

### Which generic tails warrant dispatch proofs?

Run [the replay](../../verification/metrics/tail_replay.rb) with the path to
generic_tails.rb at c84c285c, target root and trusted historical generated
project. Repeat with TAIL_LIMIT=1. The disposable project holds signatures
fixed and compares Scarp body types by file, definition line, owner, name and
singleton flag. Source inventory and bytes must match.

| Snapshot (generated signature digest prefix) | Files | Full edits | More concrete bodies | map or transaction edits | Retained |
|---|---:|---:|---:|---:|---:|
| Lobsters 146ff058b3c2 | 139 | 74 | 6 | 8 | 5 |
| CodeTriage e9421ba015ed | 70 | 12 | 1 | 1 | 1 |

All six retained changes matched the corresponding full result. Four
replaced bare untyped and two refined array elements. Diagnostics were
stable within each pair. This ranks candidates only. The names do not
establish effective lookup or frame isolation (TailCallee.rewrite).
Recheck transaction rollback, block effects and inferred intersections
before considering emission. No signatures were regenerated or verified.

### Does a nil transaction result imply a database rollback?

[TransactionResult.rewritten](../../verification/lean/TransactionResult.lean)
combines TailCallee.rewrite with a rescue boundary. Assume normal block
results satisfy A, every normal adapter result before rescue comes from a
block result, and only designated rollback exceptions are swallowed as nil.
Then the rewritten expression returns A? on normal completion. State at the
rescue boundary is preserved. Exclude nonlocal exits and recheck wrappers,
dispatch, frame access, block typing and callback effects independently.

[SQLite controls](../../verification/metrics/transaction_result.rb) passed
with Active Record 8.1.4.1 and Rails 439aad5ac9b0. A top-level rollback
removed the insert. A joined inner rollback with successful outer completion
and a Rollback raised after commit both left inserts visible despite nil.
False and object identity survived normal completion. ArgumentError escaped.

Both transaction declarations in the historical Lobsters Active Record
signatures use A?. All four improved transaction body types in the preceding
replay include nil. This checks consistency only. The adapter implementation,
block result premises and database semantics remain outside the proof.

### Which reader actually serves a Current attribute?

[CurrentRoute.retained](../../verification/lean/CurrentRoute.lean) composes
PartialLookup with CurrentCopy.frame. Check the class delegate, instance
selector, reader on the selected object including singleton methods, and
store indexing at their respective dispatch times. With exact pinned body
semantics, a fixed selected store, complete lookup snapshots and disjoint
intervening writes, a normal read retains its initial value. The model
allows arbitrary results for a changed winner. It assumes the store is the
one selected for this execution context. Proving a type additionally needs
a typed initial slot or absence, all writers and reset effects. Stage Lookup
and PartialLookup from verification/experiments/method_ast for lean-run.

[Controls](../../verification/metrics/current_route.rb) on Active Support
8.1.4.1 and Rails 439aad5ac9b0 changed the return through a singleton override
without changing either class-level reflection result. Replacing a constant
with a same-named class outside the Rails reloader reused the old instance
until clear_all. This does not describe a standard Rails reload. Invalidate
on changes of context, selected object, class identity or store provenance.
The actual application lookup and generated RBS remain unchecked.

For the earlier generic tail replay, Scarp selected Array#map on the improved
Lobsters call and Enumerable#map on the CodeTriage range with Time.utc.
These are declaration observations only. Block and receiver proofs remain open.

### When does map return a typed array?

[MapResults.exactTrace](../../verification/lean/MapResults.lean) characterizes
a finite trace of actual yields. A normal element or next emits one value,
including nil for bare next. A break returning a scalar bypasses collection.
An escaping exception gives no normal result. The sufficient rule typed
checks all emitted values and excludes break. This model conservatively treats
every break as outside the array guarantee, even a break carrying an array.

Run bin/probe --ref c84c285c --env SIGFACTORY_GENERIC_TAIL=1 -j3 on
[these synthetic cases](../../verification/metrics/map_result_cases.rb)
and repeat with 0. Both Scarp and Steep changed Array[untyped] to Array[Time]
for the range and Array[String] for the array. Runtime checks passed. Both
modes withheld all six checker results across break, next and receiver
growth. In the latter example an initially integer-only array yielded a
string added by the block.

Require pinned map and iteration semantics, frame isolation, exhaustive
control flow and stable element typing across actual yields and subsequent
effects. The theorem does not verify extraction or dispatch. The two historical
application bodies remain candidates. Only the synthetic RBS was regenerated.

### Does the range improvement survive withdrawal?

A conditional CodeTriage replay reached final RBS. Two isolated copies of
the historical project used the saved format 75 library with only
generic_tails.rb replaced from c84c285c. The latter revision's full engine
requires format 77 and refused the snapshot. The experiment pinned
CLI.fresh_facts to the existing Workspace facts (SHA256
a2d4d6214b7ba075dd5f397b2e671b9b926431849175d138026095f8c59d3ac9)
and ran the rbs command with Scarp and SIGFACTORY_GENERIC_TAIL=0 then 1.

Both completed five rounds with 83 body methods, 39 instance variables
and seven parameters. The only generated signature difference was the
UsersHelper range result changing from Array[untyped] to Array[Time].
RBS parsed the new declaration. In isolation the helper returned 24 Time
objects with hours zero through 23 in order. This refines an existing
outer type. No new method count, full Rails boot, current-engine measurement
or verified coverage credit follows. Repeat with fresh compatible facts
and verify Range iteration and Time.utc dispatch before enabling.

### Fresh Rails replay of the range refinement

On d9bd12a6, two disposable CodeTriage copies (app matching b1041cb9)
used the test environment, Ruby 3.4.10, Rails 8.1.4.1 and a fresh local
PostgreSQL 17 schema. Run sigfactory rbs with body inference and Scarp,
SIGFACTORY_GENERIC_TAIL=0 and 1, without prior signatures or cached facts.
Both generated identical format 77 facts (SHA256 c952efdd0d177e4dac69623eba5a8630e74c03460db8bc95f66bd6728135f03c).
The only generated difference was the range result Array[untyped] to
Array[Time]. Both took five rounds, reporting 89 body methods, 39 instance
variables and two parameters. A separate Scarp check on unchanged source
reported 1,388 calls classified typed in each run and identical diagnostics
(89 across 70 app/lib files, both exited 1). These are raw checker counts.

After test boot, [RangeObservation](../../verification/metrics/range_observation.rb)
checked the generated declaration for UsersHelper#available_times_of_day
and one invocation on an extended object with expected hours (0...24).to_a.
The monitored calls were Enumerable#map, Range#each and 24 Time.utc calls.
The 24 UTC Time results matched in order. The prior signature and a forwarding
Range prepend both failed the screen. This is a single-thread observation of
selected events, with trusted Ruby reflection, source alignment and runtime.
It does not certify all executions, alternative boots, or the general switch.
No Verified Coverage increment.

### Can Lean replay a boot observation?

[RangeCertificate.sound](../../verification/lean/RangeCertificate.lean)
uses MapResults on the emitted IDs. Acceptance implies the expected RBS
return label and hour sequence, the expected length and exact element ID
order from the observed UTC returns. The Ruby observer assigns local IDs
by identity and records C returns, block returns and final array contents
in one invocation. Capture the hash yielded by RangeObservation.check as JSON.
Only the block form exports evidence. Ruby checks the declaration, selected
dispatch events, actual Array identity, UTC classes and hours.

A fresh invocation in the preceding Rails test environment produced the
[normalized sample](../../verification/metrics/range_observed.json).
Run ruby verification/metrics/range_certificate_test.rb to replay it and
reject six corruptions including reordering, a foreign element and missing
block evidence. The artifact does not authenticate its origin or bind itself
to a commit. Ruby extraction and event completeness are trusted. Consistent
fabrication can pass. Count this as one observation only. No universal
method proof, Verified Coverage credit or merge decision follows.

### Does the observed method belong to the captured file?

[RangeSnapshot](../../verification/metrics/range_snapshot.rb) records source
and signature digests before a single monitored MRI load, checks the exact
method instruction sequence belongs to the compiled file and checks both
digests again. Serialize capture as JSON. Replay with the independently
selected paths, owner, method and count. Replay checks the original file
digests around RangeCertificate execution. It only validates the historical
record. Reobserve after dependency, runtime or dispatch changes. Trust the
capture process, absence of concurrent edits, file provenance and record
integrity. This cannot detect edits restored between checks. Disable bootsnap
for capture and reject missing compilation events.

On 4fb62ce1 the fresh CodeTriage test pair with SIGFACTORY_GENERIC_TAIL=0
and map_transaction produced identical format 77 facts and five rounds each.
The only changed generated declaration was the range helper's Array[Time]
refinement. Both Scarp checks exited 1 with identical 89 diagnostics.
Of 2,116 app/lib calls, 1,388 were classified typed on each side. Five raw
records changed, one map result and four union order differences. The
observed 24-element result passed bound replay. [Controls](../../verification/metrics/range_snapshot_test.rb)
rejected edits to either file, wrong owner, reversed IDs and capture after
an unmonitored reload. No general switch approval or verification credit.

### Historical replay and live dispatch

RangeSnapshot.replay reads files and checks a historical certificate.
It still succeeds after a same-byte reload or runtime-only prepend.
RangeSnapshot.reobserve first replays the certificate, then **executes**
the caller-selected trusted method on a monitored load and compares the
normalized records. Use only with a method safe to invoke in that setting.
It rejected an unmonitored reload and a forwarding Range prepend in
range_snapshot_test.rb. A newly monitored load of the original source passed.

A second CodeTriage test boot with bootsnap disabled accepted the saved
4fb62ce1 record for 24 hours. Each run checks local object identity and
dispatch shape. Across runs the comparison covers the recorded alias
pattern, type label and ordered UTC hours. Changes to dates, minutes,
other state or unobserved effects can pass. Neither check guarantees
behavioral equivalence or detects every change between observations.

### Which caller can distinguish a date change?

On dbd3318a, a fresh CodeTriage test boot pair (Scarp, body inference,
GENERIC_TAIL modes 0 and range_result) reproduced the single Array[Time]
refinement with identical format 77 facts and five rounds. Both checks
exited 1 with 89 identical diagnostics and 1,388 typed calls. Six raw
call records differed. Normalizing one relation union order left only
map. A fresh bound runtime record matched the earlier map_transaction
observation. Synthetic refinement, singleton replacement and map replacement
controls withheld the precise result. A declaration name still cannot
prove effective dispatch or resolve overload ambiguity.

In a separate counterfactual, add 86,400 seconds to each returned UTC Time.
Apply the form's time_only_with_zone and iso8601 formatters to both lists.
[OptionDiff.observers](../../verification/lean/OptionDiff.lean) accepted the
two observed 24-row lists. Labels stayed identical. Every previously
matching selected string is absent in the new values. Both arrays still
contain Time objects. This describes a hypothetical date edit, independent
of the inference switch. It covers the two projections before rendering.
It assumes trusted extraction and string matching. Browser selection,
submission and persistence remain unknown.

Run ruby verification/metrics/option_diff_test.rb for synthetic controls.
The checker expects a JSON pair of arrays of label and value strings.
It rejects unchanged values, reordered labels and partial overlap. Rejection
means the particular disjointness claim did not hold.

### Where does a date shift disappear?

[OptionCast](../../verification/metrics/option_cast.rb) observes option markup,
model assignment and a separate read-only PostgreSQL query. After CodeTriage
test boot, pass User, :email_time_of_day, the original and shifted option
pairs from the preceding experiment, and ApplicationController.helpers.
Format the model getter with to_formatted_s(:iso8601) in the supplied block.
Encode the resulting rows as JSON for bin/lean-run verification/lean/OptionCast.lean.

For each of 24 prior times, options_for_select marked exactly the old value
before the shift and none after. At the same choice index the model getter
formatted identically and the typed PostgreSQL 17 time parameters produced
equal text. Raw ISO strings sent directly to PostgreSQL time failed parsing
in this setup. The adapter conversion matters.

[OptionCast.split](../../verification/lean/OptionCast.lean) relates the
observed stages. Under a first-option fallback, the observed SQL value
changes exactly when the previous value differs from the first shifted
choice (23 of 24 rows). No browser result was obtained. This is conditional
on that client behavior. The experiment does not submit a form, persist a
record, or prove Rails conversion generally. Run ruby
verification/metrics/option_cast_test.rb for one positive and three negative
controls. No inference change is required for this counterfactual.

### Does a browser actually choose the first option?

Pass a writable forms stream to OptionCast.observe, then run
[option_browser.py](../../verification/metrics/option_browser.py) with the
JSON observations and paired HTML fragments. Use trusted local fixtures.
Chromium 156.0.8078.79 with Playwright offline reproduced 24 initial
selections on the original side and selected index zero in all 24 shifted
forms. FormData matched the original and shifted values at every manually
restored index. Joining the untouched selections to the typed SQL observations
gave 23 different normalized values. The Lean comparison accepted the same
rows. The browser observation is external to the proof. This uses isolated
single-select forms without page scripts, network submission or persistence.

Separately, the 522cd780 range iteration guard retained the single CodeTriage
Array[Time] refinement in the fresh boot pair. Facts differed only in the
order of one test library's patches. Both runs took five rounds, with
1,388 typed calls, 89 identical diagnostics and Scarp exit 1. The bound
observation matched the previous record. An independent check of the
specific application does not establish general dispatch completeness.

### Does a single declaration name identify the range element result?

[RangeOverloads.coverage](../../verification/lean/RangeOverloads.lean)
requires one positional alternative covering all integer inputs and agreement
on the result across all arity-compatible alternatives. This sufficient
condition is deliberately conservative for disjoint domains. The mapped
theorem composes it with MapResults given a complete yield trace, no break,
and a valid applicable contract for every emitted value.

Run ruby verification/metrics/range_overloads.rb ::Time utc 6 ::Time
inside the target bundle and pass its JSON to bin/lean-run on RangeOverloads.lean.
The CodeTriage RBS 4.2.0 core environment returned one alternative with
one required and six optional positions. The six-argument check passed.
Scarp records include a month union and Numeric seconds. Integer coverage
uses union membership and the Integer subtype of Numeric. The observed
Ruby 3.4.10 call Time.utc(2000,1,1,0,0,0,0,0) succeeded despite failing
the eight-position RBS check. Absence of coverage does not imply an exception.

Run ruby verification/metrics/range_overloads_test.rb for eight controls,
including conflicting alternatives in both orders. The extractor omits
project overlays by design and rejects unsupported shapes. Before use in
inference require the complete effective environment, pinned iteration and
dispatch, trusted library behavior and actual integer argument evidence.
No additional verified method or generated type is claimed.

### Does a final local read recover both sides of ||=?

[GuardedLocal.exactCoverage](../../verification/lean/GuardedLocal.lean)
characterizes normal paths. The inferred result must cover the prior value
when the guard skips the assignment or that value is truthy. It must cover
the RHS when the guard executes and the old value is nil or false.
GuardedLocal.joined gives a conservative implementation check. Require
both independently established types to fit the candidate. GuardedLocal.nullable
specializes this to a nullable record and a record RHS. Check all reaching
definitions, including implicit nil, and reject incomplete evidence,
rebindings, hidden writes, captures, partial calls and other exits.
The final local must denote the same binding through the read.

Run ruby verification/metrics/guarded_local.rb. Scarp missed String after
an unconditional fallback from String? to Integer. With an independent
boolean guard it included all observed classes. Guarding with the local
itself again lost String. The probe exhausts four boolean input pairs per
case. These are raw body reports, outside the gem's existing veto.

In a historical Lobsters snapshot the final body and initial find_by
were Comment? and the fallback find was Comment. This satisfies the
nominal inclusion check only. Multiple receiver alternatives, scalar
lookup inputs, stable bindings and actual contract applicability remain
obligations. No measured gain follows from this proof alone.

#### Isolated guarded-local downstream replay

Run against a trusted generated project with Scarp on PATH.

```sh
ruby verification/metrics/return_overlay.rb "$project" sig/sigfactory/comments_controller.rbs \
  'private def find_comment: () ?{ (?) -> untyped } -> untyped' '::Comment?'
```

Two paired runs on a historical Lobsters snapshot (controller RBS SHA-256
211a8b2dc0d5b55b4f834c67c542c40d0a250effd1b3cd4fe167f010ea2c8d7d)
matched 9,892 app/lib call sites each. Changing only this return in a
temporary copy moved 16 calls from untyped to typed and none back.
Another 12 typed sites changed receiver or result. Both sides exited 1
with identical per-file status, unchecked and diagnostic data. This is
conditional downstream impact, not a production gain or Verified Coverage.

GuardedLocal.nullable needs independent evidence for both writes. The
saved find_by result is optional and the fallback find result is scalar
under the observed String argument. Check the second argument read at
its own site. An array ID selects a collection result, even for one ID.
Reject unknown parameter shapes, changed dispatch, additional local writes
or escaping bindings. Scarp's argument type does not prove runtime route
constraints. No gem change or method certificate here.

#### Guarded finder fallback

[GuardedFinder](../../verification/lean/GuardedFinder.lean) composes with
GuardedLocal.nullable. For a normal one-argument, block-free lookup with
the modeled overloads, criterion excludes exactly array keys from a
supplied set of Integer, String and integer-array shapes. guarded needs
that set to cover the second read only when the guard holds and the old
value is nil. A singleton array still yields rows. An empty set requires
proof that no normal fallback occurs. Unknown shapes must stay unresolved.

Run `ruby verification/metrics/guarded_finder.rb sig/sigfactory/comment.rbs ::Comment`
with RBS 4.2.0. Both historical Lobsters relation declarations matched
the four find signatures and optional find_by returns. Changing either
scalar result to an array, dropping the array overload or overlapping it
with String caused rejection. This text comparison after parsing checks
local declarations only. Runtime lookup, argument coverage, applicability
of find_by, model identity, guard effects and unchanged final binding
remain obligations. No end-to-end certificate or production uplift.

#### Path segments through the fallback read

[GuardedRoute.fromRoute](../../verification/lean/GuardedRoute.lean) composes
one canonical parameter key with GuardedFinder. A present String segment
wins over body and query on a fresh merge. The modeled path setter clears
the request cache. A later cache must agree on String shape and no tracked
write may touch the key through the second read. A missing cached key is
distinct from absent cache. An injected array cache or a later string-key
assignment can defeat a symbol-key read.

Run `ruby verification/metrics/guarded_route.rb`. Action Pack 8.1.4.1
(matches the historical Lobsters lock) passed 18 synthetic TestRequest
cases covering stale cache reset, body/query conflicts, post-setter cache
replacement and controller parameter writes. Cache injection is a negative
control. No claim of reachability in an application. RouteSegments and
RouteReach supply candidate routes and write exclusions. Completeness of
their reachability, actual dispatch, middleware, controller memoization,
aliases, model contracts and extraction remain trusted or unresolved.
Recheck after route, callback, framework or parameter access changes.

#### Auditing route dependencies by removing one required key

In an isolated trusted test application run
`RAILS_ENV=test bundle exec rails runner /absolute/path/to/verification/metrics/reaching_routes.rb CommentsController find_comment id`.
The probe copies reflected facts and reruns RouteReach.held without changing
the router. In the historical Lobsters test snapshot (Ruby 4.0.10, SQLite),
both reads passed and the controller key was selected. Of 238 distinct
route facts, 11 independently caused both reads to be refused when the
required key was removed. The matching actions had 12 main router entries,
all requiring the key. Identical class/action/required sets collapse across
verbs. The runner warned about reloading Inputs from byte-identical files.

This tests sensitivity of the current analysis. It does not establish
runtime reachability, completeness of callback or alias analysis, or
absence of post-routing cache changes. Main-router counts exclude mounted
engines. No production coverage credit.

#### Callback default evaluation precedes the body

Run `ruby verification/metrics/callback_read.rb` in a standalone process.
The probe compares RouteReach.held under synthetic single-route facts
with real Action Pack 8.1.4.1 controller dispatch. With the analyzer at
042ead99, direct and aliased writes in a callback body prevented acceptance.
An unrelated write preserved String. Positional and keyword defaults
writing the same key both yielded Array while the analyzer accepted the
read. The probe intentionally exits nonzero on such a mismatch.

GuardedRoute.clean cannot be inferred from this body scan alone. Include
default expressions and their transitive calls in effect and reachability
analysis. Omitted arguments evaluate defaults before entering the body.
Supplying an argument may skip that effect. No claim about any application.

#### Callback effects in generated Shop RBS

Run `bundle exec ruby -Itest /absolute/path/to/verification/metrics/callback_emission.rb`
from the checkout under test. At 042ead99 the Shop CLI emitted String
for show after both default writes. A third fixture called read_key from
show with a segment and from a callback default on index without one.
The private reader was emitted as String despite the second path. The
show path alone has a segment. These are synthetic controllers.

In a temporary checkout, traversing the whole instance DefNode instead
of its body for names, writes, dynamic calls and reads in RouteReach.read_class
passed the five-case emission test. The unrelated key retained String and
the direct write stayed untyped. This is a candidate fix experiment only.
Recheck namespace and module traversal, real target deltas and runtime
dispatch before promotion. No change to the gem in this branch.

#### Callback defaults across lookup paths

[CallbackEffects.exact and preserve](../../verification/lean/CallbackEffects.lean)
decompose the no-write premise of GuardedRoute into the body and all
omitted arguments' defaults. A supplied argument skips its default. This
is exact for absence of writes, only sufficient for value preservation.
A write restoring the same value can still violate the premise. Assume
normal execution, correct binding flags and complete ordered effects for
the canonical key including aliases and nested calls. Include effects of
caller expressions separately. If binding is unknown, check all defaults.

At 042ead99, run `bundle exec ruby -Itest /absolute/path/to/verification/metrics/callback_mixins.rb`.
Shop RBS and standalone Action Pack callback execution over the same
sources agreed in six synthetic cases (32 assertions). Both include and
prepend retained String for unrelated writes and withheld it for positional
and keyword defaults changing the ID to an array. RouteReach scans the
whole module statement. This does not resolve the separate class-body gap
or verify arbitrary lookup, runtime patches or extraction.

#### Dispatch stability inside range mapping

[RangeLookup.exact and mapped](../../verification/lean/RangeLookup.lean)
check the effective definition version before each inner invocation and
compose with RangeOverloads.mapped. Each step includes effects since the
previous lookup, including effects of that invocation. Unknown versions
fail until a trusted update establishes the reviewed definition again.
An empty trace gives no evidence about dispatch. The trace, version
identity, complete effects, integer inputs, reviewed implementation
contract and standard outer iteration remain assumptions. This theorem
does not establish a static extractor or certify the gem implementation.

Run `ruby verification/metrics/range_lookup.rb`. Ruby 3.4.10 and 4.0.10
both observed equal Method objects before and after the map while the
second call returned String between two Time values. The synthetic class
illustrates why endpoint comparison alone fails. It is not a claim that
the inference engine accepts this class. Require a no-change argument
covering every call, or invalidate on unresolved dynamic definitions.

#### Narrowing dynamic definition invalidation

[RangeEffects.stable](../../verification/lean/RangeEffects.lean) connects
DefinitionEffects.excludesThreat to the per-invocation accepts premise
of RangeLookup.mapped. For each interval before a send, check proposed
definition writes against every possible lookup owner and selector, then
check transitive hook summaries. An unknown selector on a proven disjoint
owner can pass. An unknown selector on a possible owner or a missing
hook summary cannot. Owner identity must account for aliases, singleton
classes and ancestors that could gain precedence.

Run `ruby verification/lean/range_effects_test.rb` to stage the shared Lean
imports and compare eight Ruby singleton mutations with the checker plus
three unknown-effect controls. In three of eight cases disjoint direct
writes preserved the method. A singleton_method_added hook can redirect
even a write on an unrelated class to the reviewed definition.

Covers is an explicit assumption about complete effect extraction, including
new ancestors and hooks. The test supplies effect summaries by construction.
No automatic Ruby effect extractor or production coverage gain is claimed.

#### Direct definition overlap for range dependencies

Run `bundle exec ruby verification/metrics/range_screen.rb ROOT...` on
clean tracked app/lib sources. The probe reuses Redefined.same? for five
individual queries (Time.at, Time.utc, Range#each, Range#map, Enumerable#map).
The table counts definition rows, not calls. Direct sites count Prism
calls spelled define_method or define_singleton_method independently.

| Revision | Files | Definition rows | Direct sites | Overlaps per query |
| --- | ---: | ---: | ---: | ---: |
| Lobsters 264d589 | 139 | 846 | 0 | 0 |
| CodeTriage b1041cb | 70 | 352 | 0 | 0 |
| Campfire 8a58768 | 190 | 911 | 0 | 3 |
| Writebook 45422f2 | 117 | 570 | 3 | 0 |

All three dynamic definition rows had string name candidates and unknown
owners. Campfire's three unrestricted rows overlap every query, so do not
sum columns across selectors. A zero is only absence of a reported direct
overlap. Run `bundle exec ruby verification/metrics/range_screen_test.rb`
for six detected singleton changes including a computed selector and two
negative controls checked against Ruby Method equality in fresh processes.
This can reject candidates early. It does not discharge RangeEffects.Covers.
Hooks, runtime identity, other ancestors, config, external dependencies
and completeness of extraction still need independent evidence.

#### Identical application text under different definition hooks

Run `bundle exec ruby verification/metrics/range_hooks_test.rb`. In eight
isolated Ruby processes the checked source added one unrelated method.
The dependency loaded before that source varied. For both method_added
and singleton_method_added, inherited and prepended callbacks replaced
Time.at (four changes). Two standard and two benign cases preserved it.
The direct screen reported zero overlaps in every case. Comparing the
effective bound callback with a pre-load baseline flagged six cases,
including the two benign overrides. A difference requires review or a
summary of the hook. Equality at one instant cannot cover later changes.

On the same 516 files as the preceding screen, no bounded name pattern
matched either callback. Four Campfire and one Writebook rows had
unbounded names. The remaining 2,674 rows excluded both names under the
extractor. These counts describe app/lib definitions only. They cannot
establish absence of hooks on runtime owners. The test assumes trusted
reflection, baseline identity and a fixed host until the definition event.

#### Reusing a guarded hook across captured variable changes

[HookCaptures.preserve and complete](../../verification/lean/HookCaptures.lean)
characterize when a guarded write can be skipped for arbitrary bodies.
For the previous fixture the guard compares the added name with a watched
selector and the captured mode with a benign marker. Every possible pair
at evaluation must either miss the selector or have benign mode. Empty
evidence is refused. Completeness concerns universal safety against any
body, since a particular executed body might still preserve the target.

Run `ruby verification/lean/hook_captures_test.rb`. On both Ruby 3.4.10
and 4.0.10, 16 executions matched Lean (two hooks by selector match,
installation mode and invocation mode). The hook Method stayed equal.
Using installation mode alone would miss two changes and flag two
preserved cases. The two benign cases in the earlier fixture can be
cleared only with evidence about the captured mode when the guard runs.

Assume pure guard comparisons and complete paired contexts. The test
supplies those contexts. A rebinding, unknown alias effect, changed
comparison dispatch or untracked callback requires rechecking. No
automatic extraction or claim of improved application coverage.

#### Eligibility when the writer refuses a partial read

[RefusedCandidates.neutral](../../verification/lean/RefusedCandidates.lean)
proves that inserting a row whose observed shape is absent at any position
leaves Candidates.checks unchanged for a fixed context, graph and initial
key list. The intermediate refused lemma preserves the selected ordinary
row and the entire ordered list of held partials, including repeated keys.
A partial record read and a partial overload are separate concepts.

PR #559 (5fb4b701) shares the partial record refusal predicate between the
writer and evidence bridge. A grouped scope can project incomplete records.
The bridge clears the observed shape for a refused read. The theorem
explains that encoding. It does not establish that Ruby extracted all
scope facts or that every cleared shape was correctly refused. In
particular, changing an eligible row to a refused row can change output.
Recheck the bridge whenever writer eligibility changes.

#### Response instance variables and possibly unsaved readers

[ResponseReaders.order](../../verification/lean/ResponseReaders.lean)
characterizes the two-declaration model with rightmost selection. To
admit a nullable reader the optional declaration must come last.
afterSave covers either a valid strict or optional postcondition. It
does not prove a database transition, nor infer persistence from a call.
An absent receiver is distinct from a present receiver returning nil.

Run `ruby verification/metrics/response_readers.rb PATH/TO/message.rbs`
on the historical Lobsters generated file (source 264d589). The reduced
fixture copies the seven optional reader pairs and save signature, and
uses the reported instance variable type. Steep 2.1.0 and Scarp each
rejected 14/14 non-null claims with Message followed by Message::_Unsaved,
before and after an unchecked save call. Reversing the intersection
rejected 0/14. This is checker evidence for these signatures only.
Preserve order through emission. Recheck on checker, projection or
contract changes. Receiver presence at template reads, actual reader
contracts and remaining interface members require separate checks.

#### Reading a belongs_to association after save

[PostSaveReader.exact and fresh](../../verification/lean/PostSaveReader.lean)
separate a positive effective cache hit from a lookup using the live key.
A cached nil differs from an unloaded association. On the unloaded path
use a non-null stored key with a referenced row, unchanged live key and
visibility of that row at the read. The model assumes ordinary synchronous
reader dispatch and a cache already checked for staleness. It does not
establish those facts from Rails or model concurrent effects.

Run `ruby verification/metrics/postsave_reader.rb` with Active Record and
SQLite. Five synthetic saves succeeded under enforced non-null and foreign
key constraints. A callback clearing the in-memory association produced
nil while the stored key remained valid. Hiding the target via default
scope preserved the cached object but returned nil after cache reset.
The unchanged and visible reset controls returned a parent.

Do not strip the entire optional reader overlay on save. Prove presence
per reader and use site, including effects of callbacks, intervening
calls, aliases, cache invalidation and connection changes. A conservative
warning alone establishes neither a reachable failure nor a false finding.

#### Inductive closure of mutually assigned instance variables

[IvarInduction.solution and invariant](../../verification/lean/IvarInduction.lean)
reuse RecordClosure.least and transfer. Encode each possible tag at a
receiver region and slot as a distinct atom. Seed every initial possibility,
including implicit nil. A transfer adds an atom when all its dependencies
hold. Every concrete transition must either preserve a previously possible
fact or justify the new fact by a covered rule in the pre-state. This
includes writes through aliases, modules, callbacks and object mutation.
A missing writer is not an empty dependency list. Reject incomplete
coverage or propagate unknown and withhold affected results. Rebuild
after removing rules. Least means least rule-closed set, which can
overestimate reachable states when paths are correlated.

[IvarCopy.covers and guarded](../../verification/lean/IvarCopy.lean) apply
this to two slots with loads, duplication and copying. A saved row can
produce a fresh duplicate. Unrestricted copying can pass it back. If each
copy reads a saved row, the first slot stays nil or saved on every trace.
Evidence for that premise could be a dominating find with no intervening
invalidations. A successful update alone is insufficient. The second
slot can still hold fresh records. The model excludes destruction,
partial rows and custom duplication.

Run `ruby verification/lean/ivar_copy_test.rb`. The 36 one-step results on
Active Record 8.1.4.1 and SQLite matched Lean. The historical Lobsters
User RBS distinguishes find from dup via the _Unsaved overlay. No complete
application write certificate, inference implementation or measured
production gain follows from this synthetic replay.

### Ivar closure replay at the checker boundary

Run `ruby verification/metrics/ivar_replay.rb PATH` on a disposable-compatible
Lobsters tree with generated signatures and Scarp on PATH. The script copies
inputs before editing. At app 264d589 and generator 042ead99 (response blocks
off), Prism and Scarp agreed on five direct writes across three selected files.
Three nullable declaration experiments (plain, second slot with the unsaved
intersection, both with that intersection) each moved 137 of 9,892 app/lib
call sites from missing or untyped receiver to a reported type, losing none.
Raw diagnostics rose from 223 to 337 (+113 NoMethod, +1 ArgumentTypeMismatch).
These counts measure receiver visibility and raw checker output only.

An intersection adds requirements. It cannot be assumed to represent a union
of saved and fresh states. Assignment reports also changed with the supplied
declarations, so feeding them back as independent seeds would be circular.
Core needs independent producer facts, all-write coverage and read guards
before adoption. No new verified methods or classified false findings.

### Per-read presence after a write cycle

`IvarReadGuard.joinSafe` checks every supplied path from unknown entry.
A successful presence test on the tracked slot or a known nonmissing
write establishes presence. Preserving steps retain it. Unknown effects
kill it, including callbacks without a frame condition. A guard followed
by an unknown effect admits a missing read. `savedRead` additionally uses
`IvarCopy.guarded` on the same final state to exclude fresh records.
The extractor must cover every reaching path, preserve receiver identity
and justify effect summaries and guarded copies. No Ruby CFG proof yet.

In the preceding replay, 111 added diagnostic sites in the plain arm
explicitly reported a nullable User receiver. As a sensitivity check,
substituting two nonnullable User declarations removed all 113 extra
NoMethod sites but added two argument mismatches relative to baseline.
This substitution contradicts possible entry and query states. Use
per-read certificates only. No site has been certified by this experiment.

### Immediate receiver replay

Run `ruby verification/metrics/ivar_guard_sites.rb ROOT @user @edit_user`.
The Lobsters controller scan found 142 direct calls (14 safe navigation,
one immediate truthy branch, 127 unknown). Matching the 111 new nullable
receiver reports by file, call start and method identified one immediate
setter receiver and 110 unknowns. This narrow rule alone has little reach.

Generate with `ruby verification/metrics/ivar_guard_certificate.rb FILE @user @edit_user`
into a fresh Lean file beside IvarReadGuard and use `bin/lean-run --check`.
One conditional theorem elaborated. The digest is provenance only.
Regenerate on any edit. Trust Prism, the same-slot match and absence of
interference between test and read. Lean checks the supplied successful
transition. It does not check the source mapping, setter availability,
argument type, persistence or the whole method. No KPI change.

### Callback entry and the remaining suffix

`IvarCallbackEntry.read` composes a selected before callback with the
read transfer. The absent branch must perform a response on normal
return. The successful branch tests and preserves the same slot.
A false Ruby value alone permits entry. Run
`bundle exec rails runner /absolute/path/to/verification/metrics/ivar_callback_entry.rb`
in an isolated test app. The four synthetic combinations of a boolean
return and a performed head response matched the model.

In the Lobsters test boot, of 110 remaining sites, 79 matched one of two
selected concern guards by action method source, callback owner and
literal only/except membership. Five were in blocks. Of the other 74,
five had no later registered before or around callback, 63 had later
before callbacks only and six also had a later around callback. Counted
registrations conservatively even where later filters may skip them.
The remaining 31 comprised 18 helper sites, eight unmatched actions
and five outside the slot/action filter.

This snapshot does not establish callback invocation, the response
effects of application render/redirect, the behavior of wrappers,
or preservation through the action prefix. Direct Ruby calls bypassing
dispatch must be treated separately. No verified method credit.

### Receiver capture after a selected gate

`IvarPrefix.present` composes callback entry with a restricted prefix.
Assignment RHS, call receivers and branch predicates precede their
enclosing effects. Literal writes update a named slot with an abstract
value. The checker rejects writes to the tracked slot. Only the tracked
projection matters. No statement about the value stored elsewhere follows.

Run `ruby verification/metrics/ivar_prefix_test.rb` for ten examples.
On the previous 74-site sample, 11 matched the first receiver pattern.
Four of five sites without later before/around registrations matched.
Six more had one subsequent before callback whose resolved source
assigned true to another slot. All ten extracted prefix checks passed
Lean. One other callback and 63 unsupported prefixes remain open.

These are conditional checks. Trust source locations, extraction,
ordinary Ruby evaluation, callback selection, no intervening framework
or concurrent writes and a performed response on the absent branch.
Changing any of these dependencies requires regeneration. The local
boot adapter was exploratory. The reusable extractor takes Prism nodes.
No action, setter or generated signature is certified by this count.

### From callback prefixes to job entry coverage

Of the remaining 64 callback sites, 52 had a syntactic call in an
earlier statement (possibly conditional), three had other earlier
statements, eight needed expression descent and one lacked a callback
summary. Defer expansion until effect evidence is available.

`JobEntry.read` specializes `RestReceiver.jobRead` to a sole positional
rest argument and a selected implementation. Supply one row per possible
normalized tag vector per route. Include unknown targets in every affected
union. Unknown vectors block those targets. Require `ready` before considering
emission to avoid an empty union. Do not discard the base route when an
override can call super. The union bounds iteration reads, and does not
justify narrowing the public override's accepted arguments.

Run `ruby verification/metrics/job_entry_probe.rb` with Active Job installed.
Of five synthetic entries, four reached the base body. Counting only the
inline enqueue would miss an inherited immediate call, direct invocation
and previously serialized payload. A separate override did not reach it.
The probe's delivery preserves primitive classes. Real delivery requires
a conservative relation including any bypass, reload and callback effects.

The theorem assumes every actual entry has a represented route and faithful
tags. It checks neither source inventory nor historical queue contents.
Invalidate on lookup, producer, payload version, serialization or iteration
changes. No production RBS connection or measured coverage gain yet.

### Missing job entry counterexample

[JobEntryCounterexample.omitted](../../verification/lean/JobEntryCounterexample.lean)
uses the same supplied rows and identity delivery in two possible runtime
inventories. The candidate accepts String and passes JobEntry.ready.
It covers the String-only inventory. Adding one unobserved Integer entry
breaks soundness without changing the check. This does not contradict
JobEntry.read, which requires a represented route for the observed entry.

The general theorem unrestricted requires every singleton tag to be
possible. Only under that premise must a sound argument classifier admit
every tag. No claim is made that a particular queue accepts arbitrary
Ruby values. A two-tag witness already rules out a String-only claim.

In an isolated Shop replay on dcb9c7e3, the same app with or without an
integer payload produced in a separate process generated 592 byte-identical
RBS files. Active Job delivered the extra tag to the same implementation.
An inherited immediate invocation had the same effect. This observation
is experimental. Entry coverage and tag extraction are still external.
Do not use ready alone to narrow a parameter. Check historical input and
direct invocation separately or leave the parameter untyped.

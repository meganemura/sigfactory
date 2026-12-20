# PLAN 6 · From an unresolved new to one verified signature

Start on CodeTriage at b1041cb. Keep Shop as the regression fixture.
The earlier experiment reported 7 → 16 typed arguments and 39 → 44 typed
instance variables with no losses under SIGFACTORY_NEW_SHAPE. Overload
agreement had an estimated ceiling of seven methods and zero arguments.
These counts use different units. The constructor rule offers a small
independent specification and an observable argument gain. Neither
experiment establishes a gain in verified methods.

## 1. Reproduce and choose a witness

Pin the generator SHA, app SHA, Ruby and checker versions, flags and input
digest. Run with only SIGFACTORY_NEW_SHAPE changed, using separate caches.
List gained and lost keys by kind, then trace every gained parameter back
to the unresolved sites that stopped blocking it. Pick one emitted
initialize with known callers, no forwarding, no recursive dependencies
and a simple required argument. If no such witness exists, publish the
first missing premise per key and rank alternatives by complete signatures
they could verify. Keep the switch off by default.

## 2. Prove the exclusion decision

Use an independent relation Binds for ordinary Ruby method arguments.
Reuse [positional bounds](../../verification/lean/Positionals.lean) for
leading and trailing required, optional and rest arguments. Add required
and optional keywords, keyword rest, **nil and conversion of nonempty
keywords to one positional hash when appropriate. Keep braced hashes
distinct. Compare against [Parameters.takes?](../../lib/sigfactory/parameters.rb).

* Soundness. Under faithful shape extraction, complete candidate inventory,
  ordinary argument-preserving construction and Ruby's entry binding
  semantics, every call entering this initializer survives the filter.
  Separate binding failure before entry from exceptions inside the body.
* Precision. For exact supported shapes, prove that the filter keeps a
  pair iff Binds holds. This gives maximal rejection using binding alone.
  A compatible pair need never dispatch to this class.
* Keep spreads and uncertain forwarding open. Check the upstream guard
  for overridden new, including subclasses and extended modules. Missing
  evidence for a guard must block certification.

Compare Ruby 3.4 entry observations, the production predicate and Lean on
a 1,176-case grid and [NS1–NS10](../../test/probes/new-shape/cases.rb).
Record whether the body was entered. NS9 changes arity through super.
Test it through the whole opening decision. Mutate one rejection, delete
a reachable site and drop the forwarding guard. Each must lose evidence.

## 3. Certify one whole emitted method

For one witness, check candidate completeness against the source inventory,
then prove that every reachable bound value is covered by the input type.
Account for defaults and all other slots, result, overloads, owner and
physical RBS definition. Change a parameter in emitted RBS and require
rejection. Record the exact premises and theorem per key. A verified filter
alone adds zero verified methods. Count each complete method once, retain
the existing denominator and report partial evidence separately.

## 4. Decide what scales

Recheck the Shop 508 keys on the pinned baseline. Report CodeTriage
verified method deltas separately from parameter and ivar deltas. Check
false lines and rename coverage for output changes. Follow a constructor
write to a reader only after proving initialization, absence of earlier
escape and coverage of later writes. Revisit overload agreement if the
remaining losses justify it. Before composing settle rounds, require a
preserved invariant at the iteration cap or withhold unresolved evidence.

## First measurement and replay

At a7ce5b69 on CodeTriage b1041cb, Ruby 3.4.10 and scarp 0.3.3,
enable types from bodies in two fresh copies. Use the same test database,
config and checker. Run `bundle exec sigfactory rbs` with
`SIGFACTORY_NEW_SHAPE=0` and `=1` respectively. Both runs took five
rounds and had identical facts (SHA-256
`a2d4d6214b7ba075dd5f397b2e671b9b926431849175d138026095f8c59d3ac9`).
The local app bundle targeted x86_64-linux-gnu.

| Typed decisions | Off | On | Old key/type pairs lost |
| --- | ---: | ---: | ---: |
| Parameters | 7 | 16 | 0 |
| Instance variables | 39 | 44 | 0 |
| Method results | 83 | 85 | 0 |

The single positional gain on GithubUrlFromBasePathLine covered only
`line`. GitBranchnameGenerator gained both required keyword inputs.
For that constructor the last round rejected four unresolved sites and
kept the resolved call at app/controllers/doc_methods_controller.rb:12.
Both inputs there are String or nil. The instrumented run produced the
same generated RBS tree as the ordinary enabled run.

Run the following from the repository. APP is a fresh initialized target
with body inference enabled, no cached results and the app environment
from gem_app.sh. TRACE and REPORT are unused absolute paths.

```sh
bundle exec ruby verification/lean/new_binding_test.rb
SIGFACTORY_NEW_SHAPE=1 bin/probe --ref HEAD test/probes/new-shape
root=$PWD
(cd "$APP" && SIGFACTORY_CHECKER=scarp SIGFACTORY_NEW_SHAPE=1 bundle exec ruby \
  "$root/verification/targets/constructor_witness.rb" "$TRACE")
bundle exec ruby verification/targets/check_constructor.rb "$TRACE" "$APP" "$REPORT"
```

The 7 × 7 × 6 × 4 grid compares Ruby entry with the product and Lean.
The end-to-end probes produced two typed successes and 18 untyped outcomes
across scarp and Steep, including conservative NS9 outcomes on both.
The pinned comparison fails when either inventory loses an entry, when
a required parameter disappears or when the emitted username loses nil.

[The conditional theorem](../../verification/lean/ConstructorWitness.lean)
covers both inputs given ordinary construction, a complete inventory and
the resolved source types. The comparison pins the file text separately.
It does not establish global definition uniqueness, the source types,
all routes through custom constructors, block semantics or round stability.
No additional verified method is counted. The next experiment checks the
explicit call inventory independently.

## Independent source inventory

The same replay now scans all 70 Ruby files under app and lib with Prism.
The checker pins their relative paths and content digests to b1041cb.
It includes nested and implicit-receiver calls named new, regardless of
the receiver, and refuses unknown argument shapes. Each occurrence gets
its own index. The four unresolved sites and the resolved site in the
trace must each match a source occurrence by path, line and arguments.

[ConstructorInventory](../../verification/lean/ConstructorInventory.lean)
uses both [ArgumentBinding](../../verification/lean/ArgumentBinding.lean)
and [NewBinding](../../verification/lean/NewBinding.lean). Lean checks
the actual list produced by the scan. Both filters select only
app/controllers/doc_methods_controller.rb:12 among 45 sites. Adding a
second matching occurrence after the digest check breaks both singleton
equalities even if the trace stays unchanged.

This replaces the five-site inventory assumption for explicit new calls
in the pinned Ruby files under ordinary argument-preserving construction.
Prism and the translation into Lean remain trusted. The proof quantifies
over scanned occurrences. Dynamic sends, callbacks from other code,
templates and argument-changing forwarding remain outside that scope.
Next establish which construction paths preserve arguments and which
source type facts justify the two nullable strings.

## Constructor paths on the pinned source

The replay now also runs [a restricted source audit](../../verification/targets/constructor_path.rb).
It accepts one top-level class with no explicit parent, the two expected
instance definitions, the exact required keywords and a single direct
reference to the constructor. It rejects other textual references to the
target, including subclasses and aliases, and several dynamic definition
forms. The restriction can reject harmless edits. It is specific to this
pinned application.

[ConstructorPath](../../verification/lean/ConstructorPath.lean) models
ordinary definitions and direct construction as preserving the frame.
An escape can rewrite both shape and values. When no escape is present,
the frame survives unchanged. A successful ArgumentBinding.callStep then
implies binding, so the generated theorem no longer needs a separate
binding premise per site. The two source value bounds remain premises.

Run `bundle exec ruby verification/targets/constructor_path_test.rb` to
exercise both arity-changing and value-changing Ruby overrides. Injecting
an escape after the source audit also makes the Lean replay fail.

The event list summarizes the source audit, not a runtime dispatch trace.
The translation and correspondence to ordinary Ruby construction remain
trusted. This does not exclude reflective lookup, external monkey patches,
code generated by Rails or calls outside the scanned files. Keep this
method out of published verified counts.

## Caller values at DocMethodsController#show

[ConstructorSource](../../verification/lean/ConstructorSource.lean)
models successful evaluation at line 12. The true arm reads the nullable
users.github column. The false arm supplies the literal "<your name>".
The query explicitly projects doc_methods.path. A missing attribute has
no normal reader result, whereas a SQL NULL returns Ruby nil. The
`bounds` theorem now supplies the premise used by `selectedInputs`.
The `range` theorem also gives the reverse inclusion for independent
abstract cells. It makes no claim that all pairs occur in a running app.

The replay checks the pinned controller, schema declarations and reflected
ActiveModel reader facts before checking the Lean application. Run the
following in the disposable test app with its PostgreSQL test database
and the repository root in ROOT.

```sh
RAILS_ENV=test bundle exec rails runner "$ROOT/verification/targets/constructor_readers.rb"
```

This samples actual model readers without writing rows. The correspondence
between Rails and the abstract cells remains conditional on ordinary
reader dispatch, correct loading and casting, and the absence of writes
that change the selected values. Neither a successful presence check nor
a successful query is required on paths that never reach the call.

## First verified inference method

[GitBranchnameGenerator#initialize](2026-12/20-constructor.json) passed
the [method theorem](../../verification/lean/ConstructorMethod.lean)
on CodeTriage b1041cb with scarp 0.3.3 and SIGFACTORY_NEW_SHAPE=1.
The replay above writes an inference-only report for the settled tree.
Generate a fresh trace with the updated witness script. Earlier traces
lack the final round comparison and are rejected.

The proof connects the 45-site inventory, construction path and caller
bounds to a two-write body. Supplying a block is optional. The body never
invokes it. Its last assignment evaluates to doc_path and the RBS void
result discards that value. The abstract argument domain is exact for
independent nullable string cells. This does not assert that every pair
can occur in a deployed database.

The comparison requires the actual Results.settled? decision, identical
parameter rows on its two sides and in saved results, one parsed definition
across the generated tree and exactly one complete overload. A cached run
without a trace or a run stopped by the iteration limit cannot qualify.
This is a check of one converged run, not a convergence theorem.

The recorded run settled in five rounds. One key is verified and 17,287
are unchecked in this scope. The report uses the same key convention as
VerifiedMethods. Its in_scope field denotes contract scope, so it is false
even for this inferred constructor. The compact record retains the totals,
the verified row, assumptions and digests. Keep these counts separate
from the base Writer and Shop metrics. Next test a second constructor
without hard-coding its name in the theorem.

## One theorem for two more methods

The [second measurement](2026-12/20-case-returns.json) verified three
keys on the same 17,288-key output tree. The generated digest matches the
first run. Other constructors still had untyped inputs, so we tested
reuse on two no-argument methods with inferred results. Repo#color and
Repo#weight both use [CaseReturns.verified](../../verification/lean/CaseReturns.lean).
Neither the theorem nor [the extractor](../../verification/targets/case_returns.rb)
names either method.

Use the same replay commands above with a fresh trace. The witness now
captures typed method results on both sides of the terminating comparison.
An old parameter-only trace still covers the constructor alone. The
extractor reads direct instance methods of top-level classes with a single
case expression, a simple selector, supported literal or range tests,
string literal arms and an explicit string fallback. The subset excludes
method parameters, yields and nonlocal exits. The exact generated arm
must permit an optional block and return String. A missing or different
settled result prevents certification.

The proof permits any sequence of Boolean test outcomes and selects the
first hit. In that abstract model every normal result is a string iff
every arm and the fallback are strings. It does not prove that a particular
Ruby condition can be true, that the method terminates, or that runtime
dispatch always selects the scanned definition. The replay still uses
the pinned CodeTriage tree and its constructor checks. The public Shop
metric remains unchanged.

Next measure how many settled methods have a single literal or interpolated
string result. Check interpolation for early returns, yields and overriding
dispatch before accepting it.

## String expressions and assignment

Replaying the same trace and generated RBS as the three-key experiment
produced [nine verified methods](2026-12/20-string-returns.json). Both
SHA-256 digests match. Eight of the 15 inferred String method results
passed, plus the constructor. These are still switch-on research counts.

| Additional key | Evidence |
| --- | --- |
| EmailRateLimit#frequency_of_send_rate | Literal case arms with an instance variable selector |
| Issue#public_url, User#github_url | Interpolation with simple reads |
| User#default_avatar_url | Literal |
| UniversityController#index | Instance variable assignment |
| ReposController#default_format | Ordinary attribute assignment |

[StringReturns.normal](../../verification/lean/StringReturns.lean) proves
that a normal result equals the rendered right-hand side even when a
setter returns something else. Each splice may produce a different string
or fail. We assume Ruby's normal string conversion and ordinary assignment
semantics. The [extractor](../../verification/targets/string_returns.rb)
restricts splices to reads and excludes safe writes, early returns and
blocks. The theorem establishes the result type, not the exact set of
rendered strings or the absence of exceptions.

The remaining seven String methods need additional reasoning about
calls or parameters. Measure File.join and Array#join separately before
admitting library calls. Require evidence of the reached implementation
and its normal return type.

## Native join calls

The [ten-key measurement](2026-12/20-join-returns.json) adds
GithubUrlFromBasePathLine#to_github. Its generated digest matches the
nine-key run. The trace now records join sites. Run the earlier witness
command with a fresh app and TRACE, then use these commands in place of
the final checker invocation. PROBE and REPORT are unused absolute paths.

```sh
root=$PWD
(cd "$APP" && RAILS_ENV=test SIGFACTORY_JOIN_TRACE="$TRACE" \
  SIGFACTORY_JOIN_PROBE="$PROBE" bundle exec rails runner \
  "$root/verification/targets/join_probe.rb")
bundle exec ruby verification/targets/check_constructor.rb "$TRACE" "$APP" "$REPORT" "$PROBE"
```

The optional probe file is bound to the trace digest. Without it the
replay does not credit join sites. The [comparison](../../verification/targets/join_returns.rb)
requires the pinned tail expression, one typed checker target, an exact
core RBS declaration, native entry and return at the source location,
a string result, stable rounds and unique RBS emission.

[JoinReturns.verified](../../verification/lean/JoinReturns.lean) transfers
the native normal-result contract through a tail call. The contract and
continued dispatch to that implementation are explicit assumptions.
RBS 4.2.0 declares File.join as returning String for path operands. Some
arguments here are untyped. We assume the stronger normal-return property
for the native implementation. This does not prove operand validity,
termination or the C code itself. The probe samples one input.

| Site | Observed outcome |
| --- | --- |
| GithubUrlFromBasePathLine#to_github | File.join returned a string at line 13 |
| Repo#repo_path | Missing path before dispatch |
| DocsDoctor::Loader#path | Missing extension before dispatch |

The two missing reads apply to the tested objects. Both rows remain
unchecked. The parameter of RepoBasedController#name_from_params is
untyped, so its Array#join does not qualify for a whole-method proof.

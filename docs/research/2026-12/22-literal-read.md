# When can one literal assignment type every read?

A Rails boot shows the final binding. A method can run earlier. This experiment asks when a nominal type for a literal constant remains sound at every successful read, including reads during class definition.

## Two observations

The [Shop examples](../../../verification/literal_read/) use identical application sources in each pair. The candidate supplies only a hypothetical RBS declaration in a temporary app. The probes compare one generated method result with both runtime values. They do not infer a separate result at each call site.

| Case | During definition | After boot | Candidate method result |
| --- | --- | --- | --- |
| A nested reader first sees an inherited constant, then a new lexical binding | 90 | :shadow | Symbol |
| A missing constant invokes a custom fallback before its only assignment | :early | 90 | Integer |

Both candidate declarations match the final values. Both miss the earlier result. An explicitly qualified read and a literal method returning 90 serve as controls. The application examples are synthetic. No gain on a target application is claimed.

## Admission and invalidation

Use a resolved owner and an unconditional literal binding. Calls such as freeze require separate dispatch evidence. Container element types require separate mutation and alias evidence. Without those proofs, withhold unsupported types.

For one constant name, all possible initial bindings and later assignments must be represented as writes. Include the normal results of missing-constant hooks. Standard missing lookup that only raises contributes no normal result. If a report cannot account for an effect, mark it missing. Recheck on path, source or relevant context changes.

The modules in verification/literal_read give two sufficient strategies.

* LiteralRead.read permits a known lookup prefix that misses before the assignment and remains untouched along with the owner. Edits behind the owner do not matter.
* LiteralRead.accept_iff checks candidate membership and uniform nominal tags. It is exact for arbitrary finite sequences drawn from the supplied edits, arbitrary paths and any listed fallback. A rejection can correspond to a history impossible in a specific application.

LiteralRead.missing_denied rejects absent listed reports. LiteralRead.across_sources requires coverage of every event in the trace. LiteralRead.same_verdict proves equality to a fresh check for deterministic extraction using complete inputs and receipts with proven origin.

The file inventory, Ruby lookup paths, source extraction, completeness of context, and correspondence between nominal tags and RBS remain external assumptions. The Lean model does not verify Ruby parsing or the production cache. No gem behavior or verified coverage changes here.

## Replay

Run from the repository root with Lean 4.36.0 and the Shop bundle installed.

```sh
bash verification/literal_read/check.sh
bundle exec bin/probe -j 1 verification/literal_read/*_shop_cases.rb
```

A HOLE on an early candidate read is the expected falsifier. The files named scope and single are the baselines. The files named model and single_candidate inject the hypothetical declarations. Keep the checks separate from release probes. When an implementation arrives, rerun the baselines without injected declarations and compare generated signatures before deciding whether to enable it.

## Results on 63456ae6

Ruby 3.4.10 and Lean 4.36.0. Two Shop runtime checks passed eight assertions. Steep and Scarp each produced the same result on each pair. Across both engines, the baselines had two correct scalar observations and ten untyped observations. The hypothetical declarations had eight matches and four mismatches, one per engine and early read. These are witness comparisons, not distinct methods or coverage gains.

## First implementation check

Export the independent test once. Run it with each checkout's own test helper. Keep the same pair and inspect all generated file changes. Enable the candidate's own switch if required. LITERAL_MODE only changes the assertion.

```sh
run=$(mktemp -d)
git show origin/research/verify-literal-read:verification/literal_read/adoption.rb > "$run/adoption.rb"
# From the baseline checkout
LITERAL_MODE=baseline LITERAL_MANIFEST="$run/base.json" bundle exec ruby -Itest "$run/adoption.rb"
# From the candidate checkout
LITERAL_MODE=candidate LITERAL_MANIFEST="$run/head.json" bundle exec ruby -Itest "$run/adoption.rb"
diff -u "$run/base.json" "$run/head.json"
```

The Shop fixture starts without copied facts. It observes 90 and 7 after eager loading. The control is a direct integer literal. The second expression calls Array#freeze under a lexical refinement, so even an array with unknown elements would be wrong. Require an explicit untyped declaration for the unsupported call. On 2d35ce96 both declarations are untyped. Baseline mode passes nine assertions. Candidate mode on that same tree fails only the expected Integer assertion and the manifests agree. This protects against a false pass from rejecting everything.

## A lexical outer can supply an earlier value

The outer pair adds a third example on 2d35ce96. In app/models/math/probe.rb, Math::Probe reads PI before and after its only application assignment. Its lexical outer Math provides the earlier Float. Math is absent from the class ancestor chain. Object has no PI and the class uses Module's const_missing. Shop observes the two values in one boot. Both engines leave the baseline untyped. Injecting an Integer declaration yields two early mismatches and two later matches.

Include lexical enclosing modules in the inventory. Use the nesting of the actual definition. A qualified reopening can have different nesting from a nested definition of the same class. Unknown initial bindings preclude a uniform-tag certificate.

## Which reads can a boot snapshot cover?

A Shop subclass of Pathname read ABSOLUTE_PATH before assigning 90 to that name. Its reader returned a Regexp and then an Integer. Pathname.constants(false) omitted the private binding. In a second fixture, after eager loading, a Rake task selected const_set by a computed name and changed a reader's result from 90 to "other". GivenNames returned only const_defined? on the application text alone. Including the task as parsed or unread text made it decline. On 0466411a both readers stayed untyped with body inference off and on.

[Snapshot.lean](../../../verification/literal_read/Snapshot.lean) considers a single name, arbitrary lookup paths and successful lookups at every prefix. LiteralRead.checkpoints shows that when intervening edits are unrestricted, even a sound judge of two complete stores must reject identical endpoints. A different binding can be installed, read and restored. LiteralRead.prefix_exact characterizes the stronger evidence needed for this model. Every initial binding and every assignment must have the requested tag. Removals are allowed. LiteralRead.suffix_safe gives the forward direction for reads starting at the checkpoint.

For Core rule 6, inventory private bindings by candidate name and cover all later writers including tasks. Check earlier reads separately. Actual reachable paths may allow more precise results. Fallback returns still need readOr_safe. Neither the completeness of Ruby extraction nor the fidelity of tags follows from these theorems. This experiment leaves defaults and verified coverage unchanged.

## Can the inventory omit code reached by load?

On f0f0bbdb with literal constants and body inference enabled, a synthetic Shop task loaded a file after eager loading. That file set VERIFY_LIMIT to false. All four executions read 90 before and false after the task. The expected result under the uniform tag rule is untyped.

| Argument to load | Constant and reader in generated RBS |
| --- | --- |
| Direct path to config/limits.rb | untyped |
| Direct path to config/limits.rules | untyped |
| Local variable holding the same .rules path | Integer |
| Direct path to config/limits | Integer |

[Loads.lean](../../../verification/literal_read/Loads.lean) checks an inventory against a graph of possible loads. A known leaf has no successors. An unresolved target or a successor outside the inventory rejects the check. Cycles are allowed. Given covered roots, Loads.inside proves membership for every finitely reachable source. Loads.safe composes this with across_sources for successful reads starting from the empty store, including fallback returns.

The graph must cover all actual loads, including those through aliases and computed paths. Each actual write and fallback must be represented in a reachable report. This is conditional on extraction and the same tag semantics as Evidence.lean. The theorem does not show that the gem recovers such a graph. An implementation can conservatively decline when it cannot place a target in the analyzed inventory.

### Replaying the post-boot checks

Run [late_writes.rb](../../../verification/literal_read/late_writes.rb) from each checkout under test. Use a new output directory each time. Compare matching JSON files across revisions to identify changed RBS paths. Run adoption.rb alongside this test to ensure the implementation still accepts a plain integer.

```sh
out=$(mktemp -d)
SIGFACTORY_CHECKER=scarp SIGFACTORY_LITERAL_CONSTANTS=1 LITERAL_MANIFEST_DIR="$out" \
  bundle exec ruby -Itest "$proof_checkout/verification/literal_read/late_writes.rb"
```

On f0f0bbdb the five executions all observed 90 then false. The direct .rules and .rb loads passed. The bare file, local variable and implicit method_added cases failed with Integer for both the constant and its reader. The last case defines an instance method named const_set after boot. Ruby passes that name to the class hook even though the explicit call supplies only const_defined?. The gate requires both declarations to exist and return untyped under this rule. It is an opt-in reproduction of the adoption blockers.

Two additional cases adapt the invocation form from Review's application reader check to the same post-boot write. On f0f0bbdb the flag-off pair passed. With the flag on, send withheld the declarations while :const_set.to_proc.call retained Integer for both. The computed selector reached the writer without changing the load inventory. Recording that a method name may be invoked must also affect the decision to exclude writers.

## Can we reuse a selector report when another caller appears?

The hook and singleton-method examples both expose a missing input to the set of names a parameter can receive. In the Shop regression a class body explicitly supplies new. A method written outside that body as def Crating.last still runs with Crating as self. Its receiverless call can supply allocate. The lexical host alone cannot justify ignoring this call.

[SelectorReplay.lean](../../../verification/literal_read/SelectorReplay.lean) reuses [CallerRoots](../../../verification/lean/CallerRoots.lean) with atoms interpreted as selector identities. For an accepted report, add_calls proves that adding literal inputs and forwarding edges preserves acceptance of the same facts exactly when all new inputs are present and every new edge already propagates every known input to its destination. A cycle carrying only known names need not invalidate the result. The reject theorem rules out reuse if a previously absent name reaches a slot, even by forwarding.

This is a statement about a finite graph with unchanged targets, unknowns and identities. It assumes a conservative inventory of runtime dispatch and faithful argument binding. Unknown callers must appear as unknowns, never as an empty set of edges. Missing edges in the original extraction can make a passing report unsound for Ruby. Edits removing inputs require checking support again. The theorem neither proves the gem extracts this graph nor establishes that a given selector is harmless.

## Does the inventory identify the file Ruby loads?

On Core 89738634, the Shop override glob alone suppresses the scalar
control. Seven passing negative examples on that fixture therefore leave
open whether the rule distinguishes a safe read from a late write.

Run the earlier late_writes command with `LITERAL_LOAD_CONTROL=1` to
remove just that glob in the temporary copy. Use a new manifest directory
per run. Select `-n '/scalar|skipped|suffix/'` for the focused comparison.
The scalar check expects Integer on both the constant and its reader with
the flag enabled. The two other cases load the same config/limits.rb
from a task after boot. A data section after __END__ puts the file above
the scanner size limit without changing its Ruby statements.

In the scalar case both observations were 90. Both loads changed 90 to
false. With the flag on, the skipped file alone led to untyped. Adding
only a comment in lib/config/limits.rb caused both declarations to become
Integer. The latter is an intentional failing regression on 89738634.
The extra file satisfies a suffix test but does not contain the write.

Loads.inside relies on edges for the actual targets. A suffix match alone
cannot justify an edge to a different parsed file. Resolve against the
runtime base and require coverage of every possible target, or return
unknown. These Shop checks exercise extraction and output. They do not
prove the fidelity of the inventory or change default coverage.

## Can a glob prove which file is loaded?

Core 522b7843 fixed the skipped-file suffix example. It also recovered
the scalar control in stock Shop. To isolate the glob rule, keep
`LITERAL_LOAD_CONTROL=1` and select `-n /glob_/` in the same command.

All three tasks have the same pair of files. The original .rb prints
a marker so an empty glob cannot pass the positive control. The .rules
file changes VERIFY_LIMIT to false. On 522b7843 the unmodified path
keeps Integer and the direct .rules load withdraws both types. Mutating
the yielded string with sub! before load reaches the same .rules file
but retains Integer for both declarations. This is the expected failing
case with inference enabled.

A block parameter can retain its identity and still name a different
file. A sufficient check for this step requires the path value at load
time to remain in the covered set. A block consisting solely of loading
the yielded string avoids this particular intervening write, assuming
standard glob, iteration and load behavior. The experiment does not
establish those assumptions or exclude changes to files during execution.

## Does an indirect load reach generated declarations?

The indirect loaders in the [conditions study](https://github.com/meganemura/sigfactory/blob/6d99afaa/docs/research/2026-12/22-literal-constants-conditions.md)
also affect the Shop output on 522b7843. Run the focused fixture with
`-n '/loader_|glob_direct|scalar/'` and body inference as configured by
the fixture. The three variants use a bound method, a method passed as
a block, and an unbound method with bind_call. They all read the same
.rules file as the direct control. The file selects the constant name
from a one-element symbol array.

With literal inference enabled, direct load withdraws both declarations.
All three indirect forms leave Integer on both the constant and its
reader despite observing 90 then false. The scalar control stays 90.
The loader target is a literal in these cases. No path mutation is
needed. The missing evidence here is the edge to the file itself.

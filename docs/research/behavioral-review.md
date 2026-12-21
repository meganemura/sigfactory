# Verified Ruby Development

**Review behavior, not code.**
Let machines prove what stays the same. Let humans decide what should change.

A reviewer should be able to ask which orders qualify for free shipping
after a rewrite. Today they may have to read hundreds of edits to find
the one comparison that matters. Our aim is to answer that question,
show the evidence and keep the source diff available for inspection.

## What exists

- [Verified RBS Generation](../verified-rbs-generation.md) checks selected
  contract-derived types through withdrawal and supported RBS emission.
  Maximum retention is relative to the modeled candidates and rules.
  A signature cannot tell two different strings apart.
- Verified Findings uses evaluation order and lookup evidence to explain
  a particular failure. In a synthetic call such as `format(missing_name)`,
  failed argument resolution stops evaluation before the call. Establishing
  production reachability would require additional evidence.
- [Verified Changes](../../verification/experiments/method_ast/Substitution.lean)
  can establish equal returned text for specific Ruby substitutions under
  ownership, encoding and dispatch premises. A string-content theorem
  does not establish equality of object identity or external effects.

Lean checks statements about models. Ruby parsing, projection, observed
dispatch, framework contracts and environment snapshots remain trusted
where the individual proof relies on them. A new override, dependency,
schema or execution path can invalidate that evidence.

## Behavioral Diff — proposal

Start with an explicit observation policy and an input domain. For each
observable, compare the base and proposed program on the same inputs and
initial state. Include exceptions, termination, mutations, database writes
and ordered external events where relevant. Make exclusions visible.
A missing observation required by policy is an open obligation.

1. **Preserved.** Fold only with a replayable proof under current premises.
   Keep the code, theorem, source ranges and dependencies one click away.
2. **Changed.** Present a witness or a proved region of inputs and the
   before/after outcomes. Humans decide whether the change is intended.
3. **Unknown.** Keep unsupported code, stale evidence and failed checks
   visible. A failed proof alone is no evidence of different behavior.

Group related effects into decisions. A small review surface is the goal.
There is no claim of mathematically minimal diffs. Never add independent
hunk verdicts to infer whole-program equivalence.

## Pages scenario — simulation

The [demo](../../verification/metrics/behavior.html) uses 240 fictional
edits. Assume 238 fresh, capture-free local renames with no reflective
access. The remaining edits lower a threshold from 5000 to 4000 cents
and add an opaque callback. The changed interval for integer cents is
[4000, 4999]. Equal receipt types say nothing about extra events.
Allowing local-name reflection withdraws the rename evidence. Removing
both edits leaves a hypothetical merge candidate only under the original
assumptions. These numbers are scenario inputs. No PR is analyzed or
merged by the demo.

## Verified Merge — proposal

Bind evidence to the current base, candidate tree, toolchain, contracts,
runtime observations and policy version. Recompute the affected dependency
closure on changes. Recheck the composed patch and interactions on the
actual merge tree. Require repository checks, branch protection and
explicit opt-in. Missing, stale or conflicting evidence blocks automation.
Keep an audit trail and route intentional changes to human review.

## Next experiments for agents

- Define a machine-readable claim with scope, assumptions, evidence
  dependencies and a witness or reason for abstaining. Start with one
  pure Ruby rewrite and a negative example that changes an exception.
- Invalidate the claim on a new override and on base movement. Test two
  individually safe edits whose combination changes an observable.
- Compare reviewed decision counts with raw edit counts on synthetic
  fixtures. Report unknowns and incorrect folds separately. Keep sensitive
  application evidence out of public artifacts.

[Pages](https://meganemura.github.io/sigfactory/) reads aggregate KPI
history after Targets runs and daily. Keep the review gate, revision,
measurement date and denominators. Keep reference fixtures, conditional
method summaries, expression counts and simulated edits separate.

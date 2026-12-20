# Verified Ruby Development

**Our goal is to prove what existing Ruby code does, where it can fail,
and which changes preserve its behavior.**

A team inherits a Rails application with years of working code and
incomplete specifications. Before changing a method, they need to know
who relies on it, what it returns, and when it can fail. We want to
recover those facts from the application without first rewriting it or
asking the team to annotate every method. A maintainer still decides
which behavior is desirable.

## Four questions for one line of Ruby

[CodeTriage's Issue#repo_name](https://github.com/codetriage/CodeTriage/blob/b1041cb92c9dba6f7fc07f15d1bd1b6a8f429d80/app/models/issue.rb#L59-L61)
contains one expression, `repo.name`. Consider a proposal to change it
to `repo&.name`. The following questions have different proof obligations.

| Research area | Question | Status |
| --- | --- | --- |
| [Verified RBS Generation](../verified-rbs-generation.md) | Which values can the method return normally? Does the emitted signature reflect the evidence? | Lean checks selected generation paths. Coverage is measured per application. |
| [Verified Findings](verified-findings.md) | Under which conditions does evaluation fail, and where? | Two conditional findings reproduced on a pinned CodeTriage test checkout. |
| Verified Changes | Which guarantees survive this edit? Which callers now need to handle nil? | Proposed experiment below. |
| Verified Refactoring | Can a coordinated rename preserve the agreed observations at every relevant call site? | Long-term goal. Existing rename metrics measure edits and checks. |

The first two rows describe capabilities of the project. The table
does not claim a verified RBS signature for this particular method.
A return type constrains successful returns. It cannot by itself prove
that the method returns normally.

## From a reproduced failure to a change proof

In the [second finding](verified-findings.md#why-does-issuenewrepo_name-fail),
calling `Issue.new.repo_name` raised NoMethodError on nil. Assigning an
unsaved Repo to the same Issue made the call return `"sample"`. The
foreign key stayed nil. A rule that consults only the database column
would give the same prediction in both cases.

Here is the first proposed **Verified Changes** experiment. This diff is
a research example. The application owner must decide whether a missing
repository should be allowed.

```diff
 def repo_name
-  repo.name
+  repo&.name
 end
```

1. Evaluate both versions from the same initial state. Require the same
   association read, including cache effects. If the reader raises,
   safe navigation does not rescue it.
2. For a non-nil result, show that both versions dispatch the same
   message with the same arguments. Preserve the callee's result,
   exception and modeled effects, even if the result itself is nil.
3. For a nil result under the recorded lookup assumptions, show that
   the original raises and the proposed edit returns nil without sending
   name. Replay both states against Ruby and try a counterexample with a
   custom method on nil.
4. Trace the new nil path to callers, including those outside the
   analyzed set. Report unresolved callers explicitly. A successful
   local proof cannot justify declaring the whole patch safe.

The [current Lean model](../../verification/lean/NilAssociation.lean)
distinguishes a skipped send from dispatch. It does not yet compare
two program executions or verify the impact on callers.

For **Verified Refactoring**, start with a coordinated method rename.
Define the observations to preserve before attempting the proof. Include
receiver resolution, argument binding, results, exceptions and relevant
writes. State whether reflection, stack traces and dynamic sends are
observable. An unresolved `send` can invalidate a whole-program claim.
Changing the nil path above is an intentional behavior change and would
fail an equivalence test that observes exceptions.

## What Rattle suggests

[Rattle](https://github.com/anthropics/rattle) provides a useful example
of preserving meaning across representations. Its backend argument
starts from the semantics of an intermediate program. The translation
into that representation is part of the trusted boundary. See the
[comparison with RBS generation](../verified-rbs-generation.md#related-project).

Our starting material is a running ecosystem of Ruby programs, gems and
Rails conventions. We infer a partial description of their behavior,
state the assumptions behind it and check each step to a signature or
finding. The original developer's intent cannot be recovered from
behavior alone. The common engineering lesson is to identify the precise
claim at each boundary and check that the next artifact still carries it.

## How agents should work together

- **Maintainers and research leads** choose the property, admissible
  assumptions, observable effects and counterexamples. Review any change
  that narrows the domain or weakens a conclusion.
- **Rule authors**, including smaller models, can implement an isolated
  rule against an agreed statement. Supply positive, negative and
  deliberately altered examples. Keep evidence independent of the
  conclusion being checked.
- **Lean and CI** check the formal argument and compare it with actual
  outputs. A checked proof is only as useful as its statement. Record
  skipped cases and the denominator so that losing coverage is visible.
- **Independent reviewers** try to falsify the premises against Ruby and
  Rails. When a test and proof disagree, examine the specification,
  translation, runtime environment and test before deciding what to fix.

For each result, record the source revision, assumptions, precise claim,
replay command, a case that must fail, and the remaining unknowns.
When evidence changes, withdraw dependent claims and rerun the affected
checks. The existing withdrawal proof establishes maximality only within
its candidate set and rules. Incremental rechecking across all four
areas is a research goal.

For example, [#369](https://github.com/meganemura/sigfactory/pull/369)
enabled an extra request-parameter overload. Shop's proof expected the
old list. [#385](https://github.com/meganemura/sigfactory/pull/385)
updated the model, and [#389](https://github.com/meganemura/sigfactory/pull/389)
checked both switch settings. The lesson was to keep the exact comparison
and ensure it runs before merge. Merely counting successful checks
would have hidden the disagreement.

## Measure each claim separately

Keep [RBS coverage](../metrics.md#verified-rbs-generation-coverage)
separate from reproduced failures and false-finding rates. For changes,
report which properties were preserved, changed or left unknown. For
refactorings, publish the observation set and unresolved calls with any
equivalence result. A single percentage across these questions would
hide the differences in scope.

See the [research journal](README.md), [inference work](plan-6-inference.md)
and [verification plan](../../verification/PLAN.md) for experiments and
current tasks.

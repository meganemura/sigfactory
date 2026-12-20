# Verified Changes

[Verified Ruby Development](verified-ruby-development.md) asks which guarantees survive an edit. **Change 1** compares a single expression in [CodeTriage Issue#repo_name at b1041cb](https://github.com/codetriage/CodeTriage/blob/b1041cb92c9dba6f7fc07f15d1bd1b6a8f429d80/app/models/issue.rb#L59-L61).

```diff
 def repo_name
-  repo.name
+  repo&.name
 end
```

On a fresh Issue with no associated Repo, the exception becomes a nil return. With a Repo, both versions send name exactly once. If reading repo raises, both versions propagate that exception. This is a deliberate behavior change. Whether a missing repository should be allowed is a product decision.

## Five paired executions

We used two fresh instances with matching setup per row in a disposable CodeTriage test checkout on PostgreSQL, Ruby 3.4.10 and Rails 8.1.4.1. The [probe](../../verification/targets/safe_navigation_probe.rb) runs the original method first, then replaces only that method in the runner process with the one-character edit. The two exceptional cases use singleton methods that record an effect and then raise. Two independent runs produced identical [records](2026-12/20-change.json).

| Setup | Original | Edited | Shared observations |
| --- | --- | --- | --- |
| No cached association, nil foreign key | NoMethodError for name on nil at line 60 | nil | Reads repo once and caches the nil target |
| Unsaved Repo named sample | "sample" | "sample" | Calls name once, keeps the assigned object |
| Unsaved Repo with a nil name | nil | nil | Calls name once, keeps the assigned object |
| Reader records an effect and raises | ArgumentError | Same exception class and message | One effect, no name call |
| Repo#name records an effect and raises | ArgumentError | Same exception class and message | One name call and one effect |

The foreign key remained nil throughout. [Finding 2](verified-findings.md#why-does-issuenewrepo_name-fail) explains why the association cache matters.

## What Lean proves

[SafeNavigationChange.lean](../../verification/lean/SafeNavigationChange.lean)
takes the receiver evaluation as a shared result and post-read state.
A subsequent send is a function of that state and the receiver. The
observations include a normal value or exception and the final modeled
state. For any such send, the following hold.

- **preserved** proves equal observations if the reader raised or returned
  a non-nil object. This includes false, nil returned by name, and a
  callee that writes to the modeled state before raising.
- **changed_iff** proves that observations differ precisely when the
  reader returns nil and sending name to nil would do something other
  than return nil with the post-read state unchanged. A custom NilClass
  method could return a value or perform a write that the edit skips.
- **fresh_change** and **assigned_preserved** connect those results to the
  cache and dispatch rules from finding 2 under explicit correspondence
  assumptions. For ordinary lookup on nil the old send raises, while the
  edited expression returns nil and preserves the post-read state.

The [replay checker](../../verification/targets/check_safe_navigation.rb)
pins the source, checks the exact diff and Prism navigation flags, and
generates ten Lean equalities comparing model predictions to both sides
of each recorded pair. The recorded state includes cache category and
selected call and effect markers. Equal observations do not imply
identical VM traces, timings or arbitrary external effects. We trust
the parser, probe and translation into the model. Both executions assume
the same receiver evaluation and send semantics. Nontermination and
concurrent changes are outside the model.

## Caller impact remains open

In [fetcher and comments_fetcher](https://github.com/codetriage/CodeTriage/blob/b1041cb92c9dba6f7fc07f15d1bd1b6a8f429d80/app/models/issue.rb#L21-L35)
the fallback expression is `repo.try(:name) || repo_name`. An earlier
argument evaluates `repo.try(:user_name) || owner_name`. On a fresh
issue the earlier fallback may already fail at `repo.user_name`. Prove
that the edited call is reached before attributing a change to either
caller. Elsewhere a caller expecting a string might now call a method on
nil. No application-wide safety, production reachability or refactoring
equivalence is claimed. The upstream application was left unchanged.

## Replay

From the project root with the pinned CodeTriage submodule, project
bundle and Lean toolchain installed, replay without booting Rails.

```sh
bundle exec ruby verification/targets/check_safe_navigation.rb \
  verification/targets/codetriage docs/research/2026-12/20-change.json
bundle exec ruby verification/targets/check_safe_navigation_test.rb
```

To record new pairs, set APP to a trusted disposable test copy of the
pinned application with its bundle and PostgreSQL test schema prepared.

```sh
root=$PWD
trace=$(mktemp -d)/change.json
(cd "$APP" && RAILS_ENV=test SIGFACTORY_CHANGE="$trace" bundle exec rails runner \
  "$root/verification/targets/safe_navigation_probe.rb")
bundle exec ruby verification/targets/check_safe_navigation.rb "$APP" "$trace"
```

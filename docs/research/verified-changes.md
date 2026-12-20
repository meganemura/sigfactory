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

## Caller impact

**The local exception disappears, but neither caller gains a successful
result in the 32 paired setups.** The same edit moves two failures into
File.join. These are two callers of one change. The counts describe an
enumerated experiment and give no estimate of production frequency.

[Issue#fetcher and Issue#comments_fetcher](https://github.com/codetriage/CodeTriage/blob/b1041cb92c9dba6f7fc07f15d1bd1b6a8f429d80/app/models/issue.rb#L21-L35)
both memoize the result of a constructor. The local parameter `repo`
can differ from the association read inside `owner_name` and `repo_name`.
Ruby evaluates these keyword arguments in order.

```ruby
owner_name: repo.try(:user_name) || owner_name,
repo_name: repo.try(:name) || repo_name,
number: number
```

1. A cached fetcher bypasses the whole argument list.
2. With no argument and no association, the first fallback calls
   `repo.user_name` on nil at line 64. Neither version reaches the edit.
3. Pass `Repo.new(user_name: "explicit")` to a fresh Issue with no
   association. The explicit owner is truthy. The missing argument name
   leads to the second fallback. Before the edit, `nil.name` raises at
   line 60. After it, nil reaches the constructor. Both
   [Issue](https://github.com/codetriage/CodeTriage/blob/b1041cb/app/models/github_fetcher/issue.rb#L6)
   and [IssueComments](https://github.com/codetriage/CodeTriage/blob/b1041cb/app/models/github_fetcher/issue_comments.rb#L6)
   call File.join with that nil path component and raise TypeError.
   Neither stores a fetcher.
4. With a complete associated Repo, either fallback can read from it.
   A truthy explicit name bypasses repo_name entirely.

| Disjoint path | Pairs per caller | Before and after |
| --- | ---: | --- |
| Cached fetcher | 8 | Same cached object within each run |
| First fallback fails | 2 | NoMethodError for user_name |
| Explicit name used | 3 | Same API path |
| Fallback reads attached Repo | 2 | Same API path |
| Fallback reads nil | 1 | NoMethodError for name becomes TypeError in File.join |

The [Lean model](../../verification/lean/ChangeCallers.lean) reuses
Change 1's finish function. reaches_iff proves when the fallback runs.
changed_iff proves that the traces differ exactly when the cache is cold,
the Issue has no associated Repo, and the argument supplies an owner
but no name. failure_moves identifies both failure sites.
cache_success_preserved proves the same success flag in all cases.

The four input flags in the [record](2026-12/20-callers.json) are a
warm fetcher cache, an attached complete unsaved Repo, an explicit owner
and an explicit name. Neither explicit value means the parameter is
omitted. Otherwise a separate unsaved Repo supplies fixed strings and
nil for missing fields. Issue number is 7. A warm cache comes from a
prior successful call. The [probe](../../verification/targets/change_callers_probe.rb)
only builds fetchers. It never invokes the network operation.
Two complete runs produced identical records.

The [checker](../../verification/targets/check_change_callers.rb)
pins the source and edit and compares 64 recorded observations with Lean.
They cover selected method entries, the API path or failure site, and
memoization. The exception labels name the observed failure site rather
than a complete backtrace. The model assumes standard try, string and nil
truthiness, ordinary Rails dispatch, the specified association states
and constructor behavior. It does not settle other callers, incomplete
attached objects, persistence or request reachability.

Before proposing a fix, decide whether an incomplete repository should
be rejected explicitly or should cause the fetch to be skipped. Either
decision affects callers of the fetchers, including update_issue! and
commenting_users. Extending safe navigation alone does not answer it.

### Replay the callers

```sh
bundle exec ruby verification/targets/check_change_callers.rb \
  verification/targets/codetriage docs/research/2026-12/20-callers.json
bundle exec ruby verification/targets/check_change_callers_test.rb
```

To collect the grid again use the same isolated APP setup described below.

```sh
root=$PWD
trace=$(mktemp -d)/callers.json
(cd "$APP" && RAILS_ENV=test SIGFACTORY_CHANGE="$trace" bundle exec rails runner \
  "$root/verification/targets/change_callers_probe.rb")
bundle exec ruby verification/targets/check_change_callers.rb "$APP" "$trace"
```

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

## Change 2 — defer incomplete GitHub lookups

The [candidate patch](../../verification/targets/skip_missing_repo.patch)
targets CodeTriage b1041cb in a disposable checkout. It starts from the
original source. Direct calls to `repo_name` and `owner_name` are unchanged.
Resolve each missing component from the association, respecting explicit
overrides and independent memoized clients. Before updating, online
validation checks that **both** clients can be obtained. In seven of 64
online validation setups the old code could update the issue before
comment lookup failed. A guard on each request alone permits that write.

The new result for insufficient information is nil. At the assignment
boundary true queues an issue and false records delivery. Neither is a
safe representation of “unknown”. Nil writes neither record. The proposed
caller continues the current batch and suppresses recursive refill for a
batch with deferrals, since an unwritten issue remains selectable. This
may underfill the batch or repeatedly delay other issues across runs.

[Lean](../../verification/lean/SkipMissingRepo.lean) proves that each
repaired endpoint yields exactly the old successful path or none
(`endpoint`), and that the preflight is equivalent to having both paths
(`preflight`). For every modeled input and mode, `preserve_success`
preserves the observed event list, including normal rejection.
`no_request_or_write` limits a failed case to skip or selection followed
by completion. The [paired Rails traces](2026-12/20-skip.json) agree
with both sides of the model on all 768 runs.

| Entry point | Same normal trace | Exception removed |
|---|---:|---:|
| Update | 50 | 14 |
| Commenters | 50 | 14 |
| Online validation | 43 | 21 |
| Offline validation | 64 | 0 |
| Assignment, non-commenter | 43 | 21 |
| Assignment, commenter | 43 | 21 |

These are 384 paired scenarios, not production frequencies. The six bits
are local owner, local name, supplied owner, supplied name, cached issue
client and cached comments client. Two absent fields represent an absent
object. The fixture uses stable nonempty strings, open issue 7, fixed
responses, one subscription with limit one, one candidate and an empty
refill. The trace observes API paths, update attempts, sorted commenters,
validation outcomes, selections and assignment actions. Assignment
completion means normal return. Rails runs the constructors and caller
code. Transport, persistence and candidate selection are doubles.
No live GitHub or database effects are proved. Source translation is
reviewed manually. Repeated association reads, cache freshness, blank
strings, changing state, arbitrary batches and other consumers of the
new nullable results remain outside the guarantee.

Replay from the sigfactory root with the pinned submodule checked out.
The checker applies the patch in a temporary directory, verifies source
digests and checks every trace by Lean reduction.

```sh
bundle exec ruby verification/targets/check_skip_missing_repo.rb \
  verification/targets/codetriage docs/research/2026-12/20-skip.json
```

To record fresh observations, prepare two identical disposable test
checkouts with the test schema and bundle as above, then run each once.

```sh
root=$PWD
out=$(mktemp -d)
git -C "$AFTER" apply "$root/verification/targets/skip_missing_repo.patch"
for version in before after; do
  app=$BEFORE
  if [ "$version" = after ]; then app=$AFTER; fi
  (cd "$app" && RAILS_ENV=test SIGFACTORY_REPAIR="$out/$version.json" bundle exec rails runner \
    "$root/verification/targets/skip_missing_repo_probe.rb")
done
ruby -rjson -e 'puts JSON.generate(%w[before after].to_h { |v| [v, JSON.load_file("#{ARGV.first}/#{v}.json")] })' "$out" > "$out/pair.json"
bundle exec ruby verification/targets/check_skip_missing_repo.rb "$BEFORE" "$out/pair.json"
```

## Change 3 — refill after deferrals

Limit one, first candidate unknown, second candidate eligible. Change 2
stops after the first page and queues nothing. The [follow-up patch](../../verification/targets/batch_refill.patch)
applies on top of Change 2. Within each subscription pass it excludes
visited IDs from later queries, including deferred IDs with no assignment
record. A fresh pass can retry them. The loop stops at quota or exhaustion.
This changes selection traces even for a single deferred candidate by
allowing one final empty query.

[BatchRefill.lean](../../verification/lean/BatchRefill.lean) starts at the
nullable validation boundary. For any finite ordering of distinct candidates
with fixed verdicts, split into arbitrary pages, `pages` reduces the batch
loop to a single scan. By `erase_deferred`, removing unknowns preserves
the entire sequence of queued and delivered writes for that order.
By `exact`, the queue is precisely the first eligible IDs up to quota.
`fills` gives the smaller of quota and eligible count. `order_count`
preserves that count under permutations, even though random selection
may change the winners. `page_bound` bounds nonempty pages by candidate
count when the selector supplies disjoint pages from a finite snapshot.

This requires a complete selector while capacity remains, successful
writes, a stable subscription key, and no concurrent changes. Unread
pages after quota are a hypothetical continuation. SQL semantics, random
sampling probabilities, validation side effects, and fairness between
passes remain outside the proof. The growing exclusion list and repeated
queries for many deferred rows need measurement before adoption.

From the repository root run the [replay](../../verification/targets/check_batch_refill.rb).

```sh
bundle exec ruby verification/targets/check_batch_refill.rb verification/targets/codetriage
```

It applies both edits in a temporary copy, checks assigner digests,
reproduces the old counterexample, then runs the patched Ruby assigner
with doubles for SQL selection, validation and writes. All 605 combinations
of zero through four ternary verdicts and limits zero through four check
visit order and queued IDs independently. Lean reduces each observed
page sequence to the exact Ruby assignment writes, including delivery flags.

## Change 4 — PostgreSQL selection and NULL

At CodeTriage b1041cb, `issue_assignments.issue_id` is nullable. With
three open issues, no seen IDs and limit four, one assignment with NULL
issue_id for the subscription made Change 3 return **zero** rows in
PostgreSQL 17.12. SQL WHERE accepts only TRUE. Comparing an unmatched
primary key to NULL inside NOT IN yields UNKNOWN. The [patch](../../verification/targets/sql_selection.patch)
adds `AND issue_id IS NOT NULL` inside the subquery. It treats a missing
reference as blocking no issue. Schema permissibility and a constructed
witness leave production reachability open.

[SqlSelection.lean](../../verification/lean/SqlSelection.lean) models the
WHERE acceptance predicate over non-null natural-number issue IDs after
repo, state and subscription filtering. `poisoned` proves the original
failure. `unchanged` preserves the candidate list when the scoped subquery
has no NULL. `corrected` characterizes membership exactly by the absence
of a matching assignment and prior visit. `next_pool` and `remaining`
connect a new query to the unconsumed suffix of a permutation. With
unique keys and positive limit, `progress` gives strict decrease.
`run_exists` constructs a finite drain for any permutation chooser.
`complete` proves its flattened pages permute the initial pool, hence
no repeats or omissions. `sql_fills` then applies Change 3 to any such
stream with stable verdicts. Pages beyond quota are hypothetical.
Limit zero returns no rows and requires no drain.

### PostgreSQL evidence

The [Rails probe](../../verification/targets/sql_selection_probe.rb)
loads both patched assigners in separate namespaces and calls the real
`issues_for_sub` through Active Record with query caching disabled. It
shadows both tables with temporary copies of the test table shapes and
indexes, rolls back, and uses synthetic records. Three matching issues,
out-of-scope and NULL data, all eight assigned subsets, two NULL states,
eight visited subsets and limits 0–4 give **640 paired cases**.
In each of two runs, 148 previously empty results gained candidates.
46 pairs differed between runs due to random selection. The
[recorded run](2026-12/20-sql.json) stores assigned IDs, scoped NULL
flag, visited IDs, limit, old page and new page per row.

The [checker](../../verification/targets/check_sql_selection.rb) applies
the three patches in order, checks assigner digests and grid completeness
and asks Lean to check every returned page. `witness` proves that a passing
page is the exact LIMIT prefix of some permutation of the modeled pool.
This checks observed IDs after Rails' own first(limit). The correspondence
of SQL text to the model is reviewed manually. PostgreSQL internals,
transaction isolation across pages, concurrent changes, probabilistic
fairness and production data are outside the proof. IDs and scope are
stable and other writes must not alter the unseen pool.

Offline replay from the sigfactory root uses the pinned submodule.

```sh
bundle exec ruby verification/targets/check_sql_selection_test.rb
```

For a fresh run, set APP to an unmodified disposable b1041cb test copy
with Rails 8.1.4.1, the test schema on PostgreSQL 17.12 and temporary
table privileges. The probe applies patches only to temporary source copies.

```sh
root=$PWD
trace=$(mktemp -d)/sql.json
(cd "$APP" && RAILS_ENV=test SIGFACTORY_SQL="$trace" bundle exec rails runner \
  "$root/verification/targets/sql_selection_probe.rb")
bundle exec ruby verification/targets/check_sql_selection.rb "$APP" "$trace"
```

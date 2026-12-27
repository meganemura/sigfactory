---
name: sigfactory-integration
description: Decide whether a reviewed PR can land and verify the resulting main revision.
---

## Outcome

Give a ready or blocked decision for the current head and record the evidence. When separately authorized to integrate, follow the repository merge policy and verify the resulting tree, CI and follow-up reviews on main.

## Evidence

Inspect the author, diff, ordering and latest verdicts for the full head from `gh pr view NUMBER --json headRefOid,mergeable,reviewDecision`. Require all independent clearances for that SHA, no later holds and a successful CI passed gate in `gh pr checks NUMBER`. Account for every job.
For batches, verify each cleared head with `git merge-base --is-ancestor HEAD_SHA BATCH_SHA` (exit zero). After landing, repeat against freshly fetched `origin/main` for the merge and each head. Compare coverage on fixed inputs where applicable.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Never bypass holds, branch protection or permission limits. A handoff is not authorization. Leave blocked work open with the reason and required evidence.

## Start

Read `AGENTS.md`, `CONTRIBUTING.md` and `.github/workflows/ci.yml`. Start with `gh pr list --state open`.

## Traps

- Before starting CI on a handoff, check the proposed merge in a clean worktree. For changes under `changelog/unreleased/`, run `bundle exec ruby test/changelog_test.rb -n /test_the_entries_in_this_repository_are_lists/`. Each entry needs a Markdown list even when it has only one item.
- For changes under `lib/`, run `bundle exec rbs-inline --output=sig/generated lib` and inspect `git status --short -- sig/generated` for modified and new files. If a fix changes the head, get fresh clearance before landing.

- Head changes invalidate evidence. Recheck overlaps and confirm the draft run is registered for the batch head before marking it ready.
- Verify skips. Require the full ready run for that head, never a draft gate or a missing or pending check.
- A green run can use a stale base. Find the tested merge SHA in the checkout log. Compare its tree with the intended result and its first parent with current main. Resolve drift and verify the combined changes before landing.
- Changes to shipped contracts can alter the exact assumption count even when they touch different files. With the Shop bundle installed, check the proposed merge with `SIGFACTORY_FIXTURE=required bundle exec ruby bin/test test/shop_test.rb -n /test_check_counts_the_reads/`. Confirm the test ran. If the count changes, compare the individual entries from `sigfactory assumed` on both revisions before updating the expectation. Keep the exact assertion.

## Ordering simultaneous changes

When several ordinary changes to the generator are ready together, prefer one
whose probe archives Reviews can reuse on the resulting main. Keep urgent
fixes first. Never wait for archives, rerun CI for a match or skip any check.

Use Bash from a full checkout with a freshly fetched `origin/main`. Pass
`probe_archives` the reviewed full head SHA and its successful CI run ID.
It counts matching archive names without downloading or executing PR code.

```bash
probe_archives() (
  set -euo pipefail
  [[ $1 =~ ^[0-9a-f]{40}$ && $2 =~ ^[0-9]+$ ]] || exit 1
  run="repos/meganemura/sigfactory/actions/runs/$2"
  gh api "$run" | jq -e --arg head "$1" '
    .event == "pull_request" and .path == ".github/workflows/ci.yml"
    and .head_sha == $head and .repository.id != null
    and .head_repository.id == .repository.id
    and .conclusion == "success"' >/dev/null || exit 1
  base=$(git rev-parse origin/main) || exit 1
  tree=$(git merge-tree --write-tree "$base" "$1") || exit 1
  # Match hashFiles for one file and the tree key in reviews.yml.
  probe=$(git show "$tree:bin/probe" | openssl dgst -sha256 -binary | sha256sum | cut -d' ' -f1) || exit 1
  inputs=$(git rev-parse "$tree:lib" "$tree:exe" "$tree:Gemfile.lock" | sha256sum | cut -c1-16) || exit 1
  gh api --paginate "$run/artifacts?per_page=100" |
    jq -es --arg prefix "probe-rows-$probe-$inputs-" --arg base "$base" '
      select(length > 0) |
      [.[].artifacts[] | select(.expired == false) | .name] as $names |
      {base: $base, archives: ([range(20) | ($prefix + tostring) as $name |
        select($names | index($name))] | length)}'
)
```

A conflict, command failure or changed base leaves the comparison unknown.
Twenty archives can still be partial. Only `bin/probe` checks each row,
and Reviews runs the missing cases. Follow the usual order on a tie.

## After a history rewrite

- Freeze integration until the owner confirms the new tip. Fetch and prune,
  then start from the verified new main in a clean worktree. Never merge
  an old local main into the replacement.
- Before every merge, including each batch member, fetch the exact PR head.
  Use a full clone with replacement objects disabled. Check that main
  descends from the replacement tip. Run
  `git merge-base --is-ancestor OLD_MARKER PR_HEAD` with the recorded old
  marker. Only exit 1 rules out that ancestor. Stop on errors or missing
  objects. Compare all reachable commit IDs against the obsolete list too.
  A branch can fork before the marker. Check both raw email fields across
  the full history with `git log --format='%ae %ce'` against the known
  incorrect identity. Match that identity specifically.
- If contaminated, leave the PR open and ask its author to replay only
  their changes on fresh main. Transfer a verdict only through an approved
  old-to-new mapping with identical trees. Check CI on the new history.
- Check `git var GIT_AUTHOR_IDENT` and `git var GIT_COMMITTER_IDENT`
  against the approved identity in the active worktree. Environment values
  can override configuration. Before pushing a batch branch, check each
  locally created merge with `git log -1 --format='%ae %ce' MERGE_SHA`.
  Stop if either field differs. Recheck the final ancestry and tree after
  the server merge.

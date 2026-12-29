---
name: sigfactory-integration
description: Decide whether a reviewed PR can land and verify the resulting main revision.
---

## Outcome

Give a ready or blocked decision for the current head and record the evidence. When separately authorized to integrate, follow the repository merge policy and verify the resulting tree, CI and follow-up reviews on main.

## Evidence

Run `ruby bin/lane NUMBER` from a checkout of main. It names the lane, the verdict on the exact head and a red main.

- Light: a successful CI passed gate for that head is enough. Land it at once and ask for no verdict.
- Judged: also require its CLEAR with no later HOLD (exit 0). `bin/lane` links the report: read which cases ran, and that they are about this change. Run one again where you doubt it. Without a CLEAR, send the change back to its maker, who starts the agent that judges. Inspect the author, the diff and the ordering, and account for every job.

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

## After landing

- Look at the CI run of the push to main. Reviews runs once for all merges
  since its last run, so its result can arrive for several at once.
- When main is red, `bin/lane` names the last green commit and the first
  red run. Find the cause among the merges between them and open its revert
  at once. Do not wait for a repair, and do not stop other merges.
- A clean `git revert -m 1` of one merge brings back code that was on main,
  so it lands on green CI alone, though `bin/lane` calls it judged. A revert
  with conflicts, or one with anything added, needs its verdict.
- Title the revert `Revert "TITLE"`, and write `Reverts #N` and the failed
  check in its description. The Reverted workflow then opens the issue that
  keeps the work in sight; check it with `bin/queue reverted list`.
- Whoever made the change brings it back, not the integrator, so other
  merges go on and nobody lands their own repair. Tell them the revert, the
  failed check and the issue. If they are gone, ask who assigns the work.
- The change comes back as a new pull request with its own verdict. It says
  `Closes` with the number of that issue. Ask it
  for what makes that class of mistake impossible, or seen before the
  merge, as a rule or a check. A repair of the one place is not enough.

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

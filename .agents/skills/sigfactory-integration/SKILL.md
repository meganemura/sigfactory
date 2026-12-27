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

- Head changes invalidate evidence. Recheck overlaps and confirm the draft run is registered for the batch head before marking it ready.
- Verify skips. Require the full ready run for that head, never a draft gate or a missing or pending check.
- A green run can use a stale base. Find the tested merge SHA in the checkout log. Compare its tree with the intended result and its first parent with current main. Resolve drift and verify the combined changes before landing.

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

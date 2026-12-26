---
name: sigfactory-learning-pages
description: Synchronize bilingual lessons, examples and the published site with current behavior.
---

## Outcome

Correct one changed claim across both languages and the site. Preserve old links, obtain reader review, submit the correction and check published pages after deployment.

## Evidence

Run `docs/learn/build.sh OUTPUT` in a fresh directory with Node 22.18 or newer. Require both languages, working reciprocal links and redirects. `lean docs/learn/examples/chats.lean` and `lean docs/learn/examples/proofs.lean` must pass for proof examples.

## Constraints

Follow [application and disclosure rules](../../../AGENTS.md#visibility). Follow the editorial and independent reader checks in the learning guide. Use invented examples. Do not publish directly.

## Start

Read `docs/learn/README.md`, `docs/learn/build.sh` and `.github/workflows/pages.yml`. Start with `git log -5 -- README.md docs/learn`.

## Traps

- Match stable file names, not lesson numbers. Compare both ordering manifests.
- Check examples against the shipped command. A clean build cannot detect an outdated claim.

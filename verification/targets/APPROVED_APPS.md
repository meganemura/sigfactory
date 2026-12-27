# Approved applications

These rules apply to external applications used for project measurements.

Only the maintainer can approve an application or change its revision. Agents must
never expand this list on their own. Check the gitlink in the current commit
with `git ls-tree HEAD verification/targets/<name>` before copying a submodule.

| Repository | Submodule | Revision | Scope |
| --- | --- | --- | --- |
| basecamp/writebook | writebook | Gitlink | Isolated verification |
| basecamp/once-campfire | campfire | Gitlink | Isolated verification |
| codetriage/CodeTriage | codetriage | Gitlink | Isolated verification |
| lobsters/lobsters | lobsters | Gitlink | Isolated verification |
| SUSE/rmt | — | `1b020c1fd655977d3182fa0a990c029d2f5cd248` | Isolated verification |
| kufu/mie | — | `8ece214dd09a13f65ed73df4b9a1d40d8139e0e7` | Isolated verification |
| alphagov/signon | — | `9f1c7d6f1269bcfbb15a9871cbca7bef0718cb19` | Isolated verification |
| rubygems/rubygems.org | — | `6f51e324634a0820c54be2fc28533b721abadc95` | Holdout measurement only. Do not tune against this app. |
| basecamp/fizzy | — | `60c5be7a935dc6ba1a5dbfe180d78ddb005083d1` | Isolated verification |

Use only the exact revisions above. Do not clone, install dependencies for, or start an unlisted application.
Approval does not guarantee safety. Work on disposable copies only. Run all
application code, including Gemfile evaluation, dependency installation,
startup and tests, inside a disposable container or VM with networking
disabled and no secrets.

Publish only aggregate counts and percentages for external applications.
Keep file and line findings, leak lists and explanations for individual
`untyped` positions private. Report potential security issues privately to
the maintainer only. Omit them from public issues, pull requests, commits
and documentation.

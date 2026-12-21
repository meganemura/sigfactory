# Can a typed file still contain unchecked code?

Campfire's test boot reported an interrupted check while stats marked the
call count complete. The hypothesis was that a partial typing still carries
observed calls. Dropping that file would discard evidence and counting it
as complete would hide a gap.

## Reproduction

Repeat the [booted bodies runs](https://github.com/meganemura/sigfactory/blob/3b0b9c72/docs/research/2026-12/21-generate.md)
with the same copies and generated signatures, invoking the checkout's
exe/sigfactory stats --json in each application bundle. The control
f4a0ad8b and the patch base 69f9cb6e share the same lib/ tree. Ruby
3.4.10, Steep 2.1.0, scarp 0.3.3 and RBS 4.2.0 ran on Linux.

| Target | Observed typed / all before and after | Files | Unread | Incomplete before → after |
|---|---:|---:|---:|---|
| Campfire 8a58768a | 3277/5254 | 190 | 0 | false → true |
| Writebook 45422f2d | 2416/3322 | 117 | 0 | false → false |

Campfire's JSON changed only in the incomplete flag and reason, which
reports one partially checked file. Writebook's JSON was identical.
No new types or verified methods follow from this change.

## Evidence and limits

Steep can return a typing that includes Ruby::UnexpectedError. Checking
that diagnostic alone failed to detect the Campfire interruption. The
scarp document carried unexpected_error in unchecked and the projection
for rename tools omitted that field. Stats now reads the interruption
evidence before that projection. The rename output stays unchanged.

An ordinary rejected call still counts as an observed error. Multiple
interruptions in one file count once. An interrupted file with no calls
still has an unknown percentage when the aggregate denominator is zero.
The test cases exercise both checkers, including a regexp back reference
in a condition. Completeness depends on checker reporting. No estimate
of missing calls, proof of method coverage or false finding count is
available from these records. Compare future gains only after checking
the incomplete flag and scope.

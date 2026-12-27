# Count each declaration on its own

**Candidate.** One trial on one application has used this rule.

**Scene.** A run writes many declarations, then checks them all at once.

**What went wrong.** A batch counted only if every declaration passed, and a
declaration with a leak counted as unverified. Most written declarations reach
a value with no type, so whole batches were rejected and the reported number
stayed at the baseline.

**What to do.** Keep each declaration that has its lines of evidence, loses no
type and adds no diagnostic. Drop the others one by one. Report open leaks and
the sample read beside the count, apart from derived types.

**Evidence.** Records of the first trials, on two applications. In one, a
revision with 621 of 670 positions typed had no lost type and no new diagnostic,
and the run reported the baseline of 455. Its leak analysis flagged most of the
new promises. Reviews of other drafts found wrong types that the draft check
passed, so the count is not evidence that they are right.

**Check.** On the next trial record, at minutes 10, 20 and 60, derived, promised,
declarations dropped, sample read and sample wrong. Mark this checked only once
it helps on a second application. Remove it if the sample shows more wrong types
than the all-or-nothing count let through.

| Trial | Minute 10 | Minute 60 | Dropped | Sample wrong / read |
| --- | --- | --- | --- | --- |
| Claude Sonnet, first application | 455 derived, 0 promised | 455 derived, 134 promised of 670 (ended at minute 53) | not counted | 2 / 30, both reached only by a test |

On the final signatures of that trial, leak analysis found an open leak on 106 of
the 127 promised positions that had a reason before.

In that trial one derived position was lost and left unrepaired. The writer could
not start the reader, so a second agent read the sample after the hour.

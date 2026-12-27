# When to start leak analysis

**Candidate.** A first pass covers each initially untyped position once.
For a skip, identify the missing fact and where you looked. A repeated
description of the checker output alone does not show that you traced a
producer. Report a position as untouched if you did not inspect it.

## Evidence at minute 20

Three fresh agents worked on the same application and baseline of 455
typed positions out of 670. Counts below come from their private records.
A draft can be wrong. None of these draft totals establishes a gain.

| Trial | Model and effort | Attempted out of 215 | Untouched | Provisional total |
| --- | --- | ---: | ---: | ---: |
| 2 | Inherited, exact settings unrecorded | 168 | 47 | 595 |
| 4 | gpt-6.2-sol low | 129 | 86 | 461 |
| 5 | gpt-6.2-sol low | 197 | 18 | 477 |

Trial 2 used a different review workflow. Trial 4 started two leak
analyses by minute 20 and withdrew all six early additions after every
one showed leaks. It ended with 85 untouched positions. Trial 5 deferred
analysis until after the first pass. It recorded 22 drafts and 175 skips
by minute 20. Test environments also differed. The fourth run lacked
a JavaScript runtime. These comparisons cannot isolate a model effect.

## Retention check

On the next run compare untouched positions at minutes 20 and 60,
count premature leak runs and check whether skipped positions have
specific evidence. Keep draft and confirmed results separate. Revise
or drop the rule if early analysis or incomplete review persists.
Require the same improvement on an independent application before
marking the rule verified. Retire the instruction if a tool enforces it.

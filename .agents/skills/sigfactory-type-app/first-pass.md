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

## What changed by the deadline

All four runs used fresh gpt-6.2-sol agents at low effort. Trials 5 and
6 deferred leak analysis until every initial gap had a recorded decision.

| Application | Trial | Initial gaps | Gaps without a decision | Confirmed typed positions |
| --- | ---: | ---: | ---: | ---: |
| First | 4 | 215 | 85 | 455 / 670 |
| First | 5 | 215 | 0 | 455 / 670 |
| Second | 3 | 678 | 610 | 249 / 927 |
| Second | 6 | 674 | 0 | 253 / 927 |

Both later runs reached zero unrecorded gaps before the first analysis.
Neither gained a confirmed type. The second application's baseline already
had four more typed returns in trial 6. Ruby changed from 3.4.8 to 3.4.10
and the suite included additional tests. The cause of the baseline change
is unknown.

Trial 5 recorded 189 distinct reasons for 193 skips on the first pass.
Trial 6 ended with 28 reasons for 652 skips. Reused wording can accompany
individual evidence. Trial 4 used one explanation for 72 returns but saved
72 distinct return paths. Neither wording nor a completed list establishes
how many original expressions were read. The final drafts still had at
least one wrong type in trial 5 and two in trial 6.

## Retention check

On the next run compare untouched positions at minutes 20 and 60,
count premature leak runs and check whether skipped positions have
specific evidence. Keep draft and confirmed results separate. Revise
or drop the rule if early analysis or incomplete review persists.
Require the same improvement on an independent application before
marking the rule verified. Retire the instruction if a tool enforces it.

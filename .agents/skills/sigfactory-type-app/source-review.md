# Read the original expression

Trial 5 produced 22 draft positions by minute 20. At least four were wrong.
A summary kept the method name but omitted safe navigation. The draft
assumed a nil receiver would raise. Reading the expression showed that a
nil receiver would return nil. This comparison uses the same draft.

For example, `items&.empty?` can return nil, while `!!items&.empty?`
always returns a boolean. Check where the receiver comes from and which
branches reach the call. If you cannot establish the contract, leave it open.

## Review while analysis runs

Keep the analysed revision unchanged. In a second terminal read the original
expressions and callers. Trace the value behind each new diagnostic first.
Record counterexamples privately, including the source location. A repair
needs its own checks. If time runs out, leave it unconfirmed.

Two fresh agents used gpt-6.2-sol at low effort on the same application
with the same tools. Trial 7 added the review during analysis.

| Trial | Draft positions at minute 20 | Waiting during analysis | Errors found by author | Additional errors found by reviewer |
| --- | ---: | ---: | ---: | ---: |
| 5 | 22 | 878 s | 3 | 1 |
| 7 | 142 | 713–773 s | 7 | 1 |

Trial 5 counted overlapping waits once. Trial 7 had only cumulative wait
times. At most 60 of its 773 waiting seconds lay outside analysis. The
draft counts already differed before the review began, so the change in
error counts cannot establish a better detection rate. Both runs ended
with 455 of 670 confirmed. Trial 7 still had ten unverified claims.

Count safe calls reviewed, missed nil paths and unresolved cases separately.
Compare with the next run, then check a second application. A run with no
relevant calls provides no evidence. Revise the rule if misses persist.

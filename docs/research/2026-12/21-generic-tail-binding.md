# Fresh names in generic tail inference

Inference Analysis observed 14 additional Campfire and eight Writebook
decisions with GENERIC_TAIL on a joint configuration. Before evaluating
promotion, test whether the checker-only local changes Ruby binding.

On 50a6797a the name screen overlooked the colon in an omitted keyword
value and the bang in an adjacent inequality. With a method v returning
1, rewriting a final [1].map { take(v:) } using the fresh local v
changes the runtime result from [1] to [nil] for an identity keyword
method. The block expression v!=1 changes [false] to [true]. A block
asking for local_variables sees [:v] in place of []. Only the checker
reads the rewritten source. These are tests of the transformation, not
evidence of a particular incorrect emitted signature.

Reserve names adjacent to operator punctuation and keyword colons.
Reject direct frame observation through local_variables, binding and
eval, including literal selectors. Computed reflection, hooks and
checker-specific contextual typing still need independent review.
Keep the feature disabled. Ask Verify for binding preservation with
implicit reads and Measure for matched measurements before promotion.

Run test/generic_tails_test.rb via bundle exec ruby -Itest. Two new
tests failed on the base. All eight passed with 65 assertions after
the change. Steep passed on generic_tails.rb. For each app, apply
GenericTails.rewrite to app and lib Ruby files and parse the result
with Prism. The counts of eligible definitions before and after were
101/101 (Campfire, 190 files), 50/50 (Writebook, 117), 74/74 (Lobsters,
139), and 12/12 (CodeTriage, 70). All rewritten files parsed. The
counts measure eligibility only.

### Generated signatures

On 76ad0140, bin/probe with --env SIGFACTORY_GENERIC_TAIL=1 against
50a6797a for cases_binding.rb reported six rows on Steep and Scarp,
zero added or removed HOLE/error. Both changed the inequality result
from Array[untyped] to Array[true | false]. Both lost that precision
on the frame-inspection control, as expected when the rewrite is refused.
The omitted keyword case had no change in its reported result. The
Ruby counterexamples demonstrate binding changes even where this probe
does not expose an incorrect signature. Keep the switch off.

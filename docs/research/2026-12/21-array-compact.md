# Array result of ActiveSupport compact_blank

Eight untyped method results in the partial Campfire tag-exits run
at 234ecb63 reported compact_blank as the first blocker. Several
subsequently call join. A first blocker count is not an expected
gain. In particular first still needs an element type and nil.

SIGFACTORY_ARRAY_COMPACT=1 asks the Rails boot for the inherited
Enumerable method on Array. Require the loaded ActiveSupport source,
the three-line implementation delegating to reject, the original
selector and native Array#reject. Emit Array[E] on the Array patch
only, preserving the declared generic name and the full input
element type. Do not subtract nil, strip false or change Hash and
other Enumerable implementations. Skip declarations already covered
by signatures, a prepended patch or a local replacement. Keep the
boot witness and the decision switch separate from ordinary inference.

ActiveSupport 8.1.4.1 on Ruby 3.4 yielded [0, "a"] for the input
[nil, false, 0, "a", " "]. Replacing Array#reject with a Ruby
method returning a String changed the result to that String and
withdrew the witness. The writer test passed 14 assertions covering
the default path, missing evidence, prepends, other receivers,
parameter preservation and RBS parsing.

This remains a high-risk hypothesis. Element callbacks can mutate
the array, subclasses can override reject, and changes after boot
can invalidate dispatch. The type requires stable elements and
dispatch throughout the operation. Ask Verify about reentrancy and
Measure about runtime checks. Compare fresh CLI runs with bodies
off and then over the same body-enabled tag-exits stack. No default
gain claimed.

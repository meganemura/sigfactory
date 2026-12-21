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

## Narrow experiment

Measure reproduced a subclass overriding reject to return different
elements. This invalidates the inherited Array[E] result in 28a6744b.
Remove that signature on this branch. SIGFACTORY_COMPACT_JOIN=1
instead uses a boot witness for native Array#join, native reject and
the ActiveSupport compact_blank body. A direct array literal creates
an ordinary array. Under stable dispatch its reject result is an
ordinary array and a normally returning join gives a String even if
the element type is unknown.

Restrict the experiment to a single expression instance method with
one definition on its line. Reject a variable or constructed receiver,
blocks, forwarding, safe navigation, nonliteral separators, rescue,
explicit returns and invalid source. Reuse the later local, collection
and redefinition guards. No type is assigned to the intermediate
collection. Five assertions cover positive and negative syntax and
cache switch registration. Subclass inputs are excluded. Refinements,
changes after boot and reentrant method replacement remain outside
the evidence. No formal verification or measured gain claimed.

### Dispatch invalidation

A refinement of Array#join returning 42 changed [1, 2].join to
Integer under using. The boot witness cannot see that lexical change.
Reject visible using, refine, direct method replacement, aliases,
undefinition and computed define_method targets in checked sources
and additional Ruby files from app, lib and config/initializers.
Invalidate cached decisions when those additional files change.
A parse failure disables the rule. This deliberately sacrifices
precision for unrelated definitions with the same selectors.

Two tests passed 28 assertions. A source census of 213 Campfire
files found three eligible sites. This is an upper bound for direct
exits on that census. It excludes effects on callers. Dynamic code,
external files and reentrant changes can still invalidate dispatch.
The CLI run for 9c1d67a2 predates this screen.

## Body-disabled replay of 28a6744b

Partial Campfire 8a58768a, Ruby 3.4, test environment, scarp, fresh
`sigfactory rbs` then `sigfactory stats --frozen --json` on 190 files.
Changing only SIGFACTORY_ARRAY_COMPACT from 0 to 1 left source returns
at 27/888. Typed calls rose from 3269 to 3280 of 5254 and error calls
rose from 34 to 35. False findings remain unclassified. The subclass
counterexample rules out adopting this contract despite the call gain.

## Reflective replacement

Measure found that Array.send(:define_method, :join) { 7 } bypassed
the direct selector check in 37c9348f. Refuse reflective calls with
unknown selectors, nested sends and eval sites. Visibility changes
with literal selectors remain admissible under standard dispatch.
The focused suite passes 38 assertions. In 213 Campfire source files
the conservative filter removes all three candidate exits because of
one computed public_send. Do not promote this experiment. A future
rule needs evidence about receiver and selector reachability, including
whether a send can mutate the library between boot and dispatch.

The rejected broad contract added seven internal method decisions
(six String, one array with nullable string elements) and no parameters
or variables against tag-exits in the body-enabled joint experiment.
These decisions are not declaration counts. In the body-disabled
comparison the extra diagnostic was Ruby::UnresolvedOverloading.
Both runs had one interrupted file.

The emitted app/lib declaration comparison on the same source files
confirmed all seven additional returns (236 to 243 of 888). Parameters
stayed at 24/484 and ivars at 26/151. Total coverage moved from
286/1523 (18.78%) to 293/1523 (19.24%) in the rejected experiment.
This is a partial Campfire replay with joint research flags, no
production gain. Both runs used the same declaration counter from
the local verification/targets checkout.

## Narrow join replay before reflective guards

Partial Campfire 8a58768a, joint tag experiment 234ecb63 compared with
9c1d67a2 using SIGFACTORY_COMPACT_JOIN=1. The emitted source returns
rose from 236 to 239 of 888, parameters stayed 24/484 and ivars 26/151.
Total rose from 286 to 289 of 1523 (18.78% to 18.98%). The reflective
counterexample invalidates this gain. The later conservative source
scan on 81e22a63 admits zero sites. No promotion.

## Selector composition

SIGFACTORY_JOIN_SELECTOR=1 combines the compact join experiment
and H_lookup. Compute the full replacement inventory from the same
files used for the join veto. Only a computed public_send removed
by BoundedLookup at that path and byte offset can discharge its
own veto. An unknown caller, another reflective site, or a method
object still blocks inference. The focused suites passed 106 assertions
across 10 tests. This assumes exhaustive callers and stable dispatch.

The 213-file partial Campfire inventory including initializers still
admits zero of the three candidate returns. Two additional prepend
sites lack a settled method footprint and therefore fail the check
for first. This does not demonstrate an actual override. It shows
why the earlier checked-file H_lookup estimate cannot be extrapolated
to the full boot inventory. Keep the experiment off. A subsequent
experiment needs to account for initializer-defined modules and
the distinction between missing and empty method inventories.

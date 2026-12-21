# Recovering initializer method names

The selector experiment ee708e6e failed closed on two initializer
prepends. In a partial Campfire 8a58768a test boot one module had
no namespace and one had no listed methods. Runtime reflection found
two private methods on one and one public method on the other.

SIGFACTORY_BOOT_FOOTPRINT=1 requests fresh boot evidence for the join
selector experiment. Keep COMPACT_JOIN, JOIN_SELECTOR and LOOKUP_PREMISE
enabled with the SIGFACTORY_ prefix for this comparison. It scans
simple module headers, avoids pending autoloads, and requires a module
with no other ancestors, no own singleton methods, native Module hooks
and initializer-local instance methods. Unsupported method names
exclude the entire module. The caller checks the exact source list
against the observed list, including private methods. A known prepend
receiver alone does not establish what the module contributes.

This is experimental. We assume constant identity, standard reflection
and stable dispatch after boot. Module replacement, hidden undef entries,
altered hooks or changes to the constants during initialization can
invalidate the inference. The general lookup path gets no new evidence
from this switch. Verify would need to address the composition of these
assumptions before promotion.

The 213-file local census with separately collected method rows went
from zero to one admitted selector and three candidate String exits.
These are eligibility counts only. Focused selector and reflection tests
passed 114 assertions in 11 tests. No default improvement is claimed.

## Local CLI result and tail experiment

In the partial Campfire 8a58768a replay on 6237150a the generator
completed seven rounds. Against the saved tag-exits run, the same
1523 source slots in the generated RBS gained three String returns.
Returns moved from 236 to 239/888. Parameters held at 24/484 and
ivars at 26/151. Total moved from 286 to 289/1523 (18.78% to
18.98%). These are joint experimental results. They include the
unresolved lookup premise and do not establish a default improvement.

SIGFACTORY_JOIN_TAIL=1 allows one preceding local assignment from
map with a literal block. The method must end in the same join on
a compacted array literal. A return from inside the block could
escape the method before join. Keep the nonlocal exit exclusions
over the full def and exempt only that exact block node. Preserve
the dispatch checks, return inventory and literal receiver test.
No contract about the map return value is needed on a normal exit.
This assumes no dispatch replacements during the prefix or joining.

With the same 213 source files and boot facts, the selector scan
admits four sites instead of three. One more eligible site is an
upper bound on direct gains here. Check generated RBS and diagnostics
separately. The focused tests passed 57 assertions.

On 0a5018ab with the same seven rounds the generated diff changes
only embed_text to String. Returns reached 240/888 and total reached
290/1523 (19.04%). Parameters and ivars held steady. Frozen CLI
stats reported the same 3364 typed, 1805 untyped and 85 error calls
out of 5254 on both sides. The extra result has no measured call
coverage benefit. Prioritize evidence for shared inputs next.

## Constructor settlement ceiling

In the same Campfire checkout at 0a5018ab, use Assigned::Code over
213 Ruby files in app, lib and config/initializers with the saved
templates. Apply Assigned::Verdict#variable to each written field
using the boot controllers and model names. In an isolated process
repeat on the same code object after setting only @loud to false.
This deliberately removes an obligation and must not ship.

Settled fields moved from 38 to 96. Intersecting the 58 extra
owner and field pairs with emitted nullable variables leaves nine.
They comprise two mutexes, four hashes, an array of mutexes, a
connection and a string. The idle hash also has a later assignment.
The other 49 have no matching typed field in this output. This
estimates where a nil refinement might be useful. It gives no
measured increase in declaration coverage.

Seven individual files set the global veto. They include a computed
selector, a YAML load and mixins in load hooks. Proving an ordinary
constructor exit alone does not exclude allocation by a loader,
reentry before assignment, a changed ancestor or a later write.
Keep the veto and ask Verify about per-owner exclusion evidence
in sigfactory-1552, comment 712275c2. A falsifying example is an
unrelated-looking load that restores an instance of the tracked
class without calling initialize.

Verify's response on the coordination epic points to
MixinFootprint.safe and boundedCalls. A disjoint receiver alone
cannot exclude a hook that reopens the target. RestoreEntry.closedExact
addresses constructor arguments only and RestoreEntry.independent
separates restoration effects on fields. Even YAML.safe_load with
no permitted classes can invoke a registered domain type callback.
Do not weaken the veto on that evidence.

## Constructor argument bottleneck

The seven-round joint run contains 54 initializer parameter decisions.
All are untyped. For 48 the first reason is the same unresolved new
with zero arguments. Three are held by a Struct builder, two by an
Array ancestor and one by an extension. A first reason identifies
the next check to run. Removing it does not guarantee a gain.

Replay the joint switches with SIGFACTORY_INITIALIZE_ARGUMENTS=1.
Record the decision inputs locally and compare them under the strict
and arity-only screens. Only the actual CLI replay can measure a
fixed point. The arity-only screen cannot account for an indirect
constructor call, a custom factory or a later class replacement.

On the 213 files, calling Parameters.indirect_construction per file
found three files. Two forward named block parameters, one for an
archive reader and one for synchronization. The third uses public_send
with a computed pagination direction. Named block forwarding may
preserve an incoming Proc, but its producer and any reassignment
still matter. The pagination selector requires the receiver and
effect checks above. Clearing only one file cannot discharge the
global check. Keep the original guard.

### Seven-round result

Campfire 8a58768a, same partial boot and joint flags as join-tail,
with only SIGFACTORY_INITIALIZE_ARGUMENTS added. At 25d80066
the output tree compared byte-for-byte equal to the original
join-tail signatures. The CLI reported 215 internal method decisions,
32 variable decisions and 24 parameter decisions, unchanged. The
source inventory therefore remains 240/888 returns, 24/484 parameters
and 26/151 fields. All 54 initializer parameters remain untyped.
Only 48 refusal reasons changed, from the first unresolved new to
the first indirect call.

Reapplying the parameter decision function to the final call rows
without the indirect veto and with arity filtering admits exactly
two inputs, Method and String, the same as in the first round.
Without arity filtering the count returns to zero. The two are
conditional candidates. Do not promote the arity-only screen.

Six unresolved new calls remained in the last snapshot. In a
diagnostic replay only, removing all six along with the indirect
veto gave exactly the same two parameter decisions. Further effort
on these six receivers alone has little observed leverage here.

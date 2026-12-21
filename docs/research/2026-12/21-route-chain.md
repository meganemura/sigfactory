# Route helpers on the boot application

Four direct returns in the local partial Campfire 8a58768a body
experiment end with a named path on Rails.application.routes.url_helpers.
The emitted helper already returns String. Rails.application has a
contract, but the general Engine and RouteSet skeletons cannot name
the application's helper module.

SIGFACTORY_ROUTE_CHAIN=1 specializes the surviving application result
through synthetic RBS subclasses. This confines the named helpers to
the boot object. A direct subclass of Rails::Application, an existing
route set declaration, a nonempty route inventory and H_routes are
required. Skip singleton application overrides, local route definitions
and synthetic name collisions. The no-argument overload precedes an
untyped fallback for routes with a block and url_helpers with options.
Keep the existing path and URL signatures and their exclusions.

An isolated scarp fixture with a direct call, a different engine,
url_helpers(false) and routes with a block gave 8 to 11 typed calls
of 16 and zero error calls on both sides. Only the direct result
changed from untyped to String. The writer test checks RBS parsing,
a missing contract, absent source evidence, an engine, an override
and the default-off path. It passed 11 assertions. The checker fixture
tests overload resolution separately from the writer.

This is a high-risk hypothesis. A source spelling check cannot exclude
a prepend, dynamic replacement or mutation after boot. Custom routing,
lazy route loading and a changed cached module can invalidate dispatch.
The synthetic subclasses approximate object identity and may affect
assignability or hide more specific methods. Verify should review
singleton identity and overload selection. Measure should check
independent runtime identity, inherited methods and error deltas.
Do not enable by default. Compare against 89a6f345 with the same
lookup, controller, yield, view and leaf switches and bodies enabled.
Four candidates are not a measured application gain.

## Receiver transfer

Verify and Measure independently reproduced a fresh route set
counterexample to 998a55c8. The initialized set has a named route,
but routes.class.new creates a different object without the helper.
The synthetic subclass leaked through class. The same problem can
arise one step earlier at application.class.new.

Give both synthetic receivers a class method result (instance method
named class) pointing to the corresponding ordinary class object.
This forgets the refinement before construction. A shipped-contract
fixture now checks emitted application, routes and helper RBS without
injecting the application contract. A scarp replay of the generated
route declarations yields String only for the direct path and untyped
for both fresh receivers and url_helpers(false). In a separate Steep
fixture consuming all four results as Integer, the only diagnostic is
the expected String mismatch on the direct path.

This addresses those two transitions only. ReceiverTransfer at
e25783f0 still requires independent observations for other operations.
Duplication, cloning, reloading, method replacement and changes in
the underlying helper inventory remain open. Returning the base route
class also loses lazy subclass precision. Keep the experiment off.
The original local target run uses 998a55c8 and must be kept separate.

## Mutable inventory

Measure replayed e554955b on Shop and confirmed both fresh receivers
lost the incorrect helper claim. The boot route set can still lose
its helpers through clear! without changing identity. Replacing
@routes reflectively also invalidated the observed helper. Both
operations left a false String claim in that revision.

Veto the experimental route premise across the checked files on
parse failure or visible inventory mutations. Include aliases, literal
selectors, reflective setters and parallel writes. This conservative
screen can also reject unrelated mutations. It cannot establish that
unchecked hooks, computed selectors, escaped objects and reloads
preserve the inventory. Keep off pending independent replay. Three
tests passed 40 assertions including the two mutation shapes.

## Unchecked library files

Measure moved clear! into lib/route_clear.rb on Shop. The Steepfile
omitted lib, so the previous veto never saw the mutation. Under the
route experiment, include app, lib and config/initializers Ruby files
alongside the checked sources and hash the extra files with the
decisions. A regression verifies adding and editing an unchecked
library invalidates the cache and withdraws the premise for clear!.
The focused suite passed 47 assertions. This does not cover all
executable inputs, generated code, templates or external gems.

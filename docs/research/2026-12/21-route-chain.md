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

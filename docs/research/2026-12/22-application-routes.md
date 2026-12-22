# A route set belongs to one application object

Typing Rails::Engine#routes globally would also type unrelated engines.
Even the application's own class is too wide. Rails accepts
`app_class.create(routes: 7)`. With the standard Engine#routes body,
the new object's routes returns 7 while Rails.application still has a
RouteSet. The archive conformance checks this through the public constructor.

Use the RBS-only ApplicationObject subtype to describe the booted instance.
Check the public reader's owner, the stored RouteSet, the engine and
application bodies and the absence of a visible slot replacement or late
override. Keep the ordinary engine declaration untyped. A checked
instance_variable_set on the selected object withdraws the conclusion.
No claim is made about the return of url_helpers itself. The remaining
assumption is that unchecked code keeps the booted slot and method intact.

## Local comparison

Base 23bef828, Ruby 3.4.10, test SQLite, Rails 8.2.0.alpha, no RBS
collection, body inference enabled. Scarp counted the same app/lib files
and call locations in each pair. Before implementation, simulating only
the application subtype and its routes method gave 2 additional typed
calls on Writebook (117 files, 3,322 calls) and 6 on Campfire (190 files,
5,254 calls), with no diagnostic changes. This comparison bypasses guards
and is only a candidate estimate.

The generated Writebook RBS did contain the subtype. Reverting only
Rails.application to its former return in a copy of that output confirmed
2,366 to 2,368 typed calls of 3,322. The same 286 diagnostics remained
and no calls lost types. Campfire kept its ordinary application class.
The late-mixin check reports a dynamic dispatch in the checked code,
so none of the six simulated calls are counted as gains. No change to
that check is proposed here.

The local Shop generation and application regression tests passed 13
and 35 assertions. Verify independently reported 72 assertions over
eight Shop boots per tree, including an alternate application instance,
alias writes and overrides. These are finite regression checks. The
effect on slots and the complete default target comparison remain open.

# A write of `params` through an object the code was handed

A controller's `params[:id]` is a `String` where every route gives the segment and nothing on the way writes it.
The check knew `params` on self alone.
`before_action { |c| c.params[:id] = 1 }` writes the same object through the block's parameter, so the read stayed `::String` where it held 1.
So did `itself.params[:id] = 1`, `c.params = { id: 1 }`, `c.request.path_parameters[:id] = 1`, and a write of `@_params`.

A call named `params` with no argument now counts on any receiver that is not a constant, since a name does not tell the class of an object.
A controller may also be handed to code in another file, such as `Preparer.new(self)`, which the reach does not follow.
Where a file under `app/` or `lib/` changes the params or the request of an object it was handed, or lets them go, no segment of the app is typed.
The same holds where the text of a view or a helper writes `params`, which is the controller's own object.

Two smaller ways to the writer of `request` are closed with it: a name in two literals (`send("req" "uest=", 7)`), and an override that changes the array it hands to a bare `super`.

## Measured

Probes on a booted shop, with Steep and scarp, 42 rows against the branch before: 10 holes gone, none new.
No slot changes on Lobsters (417 of 1,380), Writebook (178 of 813), or Campfire (45 of 1,453): no file of the three reads `params` from another object.
A template that hands `params` to other code is not followed, and a name built at run time stays unseen, as before.

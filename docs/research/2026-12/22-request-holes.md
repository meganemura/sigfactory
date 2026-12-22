# Two ways past the premises of `request` and `params`

A controller's `request` is typed while only the library's own code calls its writers.
The check looked for calls by name, so `alias swap request=` followed by `swap(7)` went unseen, and `request` stayed `::ActionDispatch::Request` where it held 7.
The check now counts each way that names a writer: an alias, a method object, the writer's name as a symbol or a string, a multiple or an operator assignment, and an override that gives `super` another value.
A computed name still goes unseen, as before.

A segment of the route is a `String` while nothing on the way writes `params`.
The check read a method's body and not the default values of its parameters.
A filter is called with no argument, so `def prepare(x = (params[:id] = 1))` writes the key in every request.
The defaults are now read with the body, as is another name for `params`, `params=`, and `request=`.

## Measured

Six probes on a booted shop, with Steep and scarp: 6 holes on main, all 6 untyped after.
On Lobsters no slot changes (417 of 1,380), and none on Writebook and Campfire.

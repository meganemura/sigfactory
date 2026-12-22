# Two ways past the premises of `request` and `params`

A controller's `request` is typed while only the library's own code calls its writers.
The check looked for calls by name, so `alias swap request=` followed by `swap(7)` went unseen, and `request` stayed `::ActionDispatch::Request` where it held 7.
The check now counts each way that names a writer: an alias, a method object, the writer's name as a symbol or a string, a multiple or an operator assignment, and an override that gives `super` another value.
A computed name still goes unseen, as before.

A segment of the route is a `String` while nothing on the way writes `params`.
The check read a method's body and not the default values of its parameters.
A filter is called with no argument, so `def prepare(x = (params[:id] = 1))` writes the key in every request.
The defaults are now read with the body, as is another name for `params`, `params=`, and `request=`.

A reader of a library's variable also holds only while nothing else writes the variable.
`attr_writer :_request` makes a writer of `@_request`, and no text names the variable, so `self._request = 7` went unseen.
The check of writes now reads the calls that make a writer (`attr_writer`, `attr_accessor`, `attr`, and the `attr_internal` ones), on the class they are called in.
Where an argument is no literal, any name the text holds as a symbol or a string counts.
Any backslash in a file now sends it to the parser, since Ruby reads `:"re\quest="` as `:request=`.

## Measured

Probes on a booted shop, with Steep and scarp: 6 rows, and 8 rows of a second set, were holes on main, and all are untyped after.
On Lobsters no slot changes (417 of 1,380), and none on Writebook and Campfire.

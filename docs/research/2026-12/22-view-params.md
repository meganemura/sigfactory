# Reads of params in a view, as a list of what is allowed

A route key is a `String` while nothing on the way writes the params.
A view and a helper hold the controller's own params, and a pattern looked for writes in their text.
Five forms went past it: a local that holds the params, `tap`, a bracket inside the key, a helper's local, and `request.parameters` in a helper.
Each gave 1 where the type said `String`.

The pattern is gone.
The Ruby of each view and helper is parsed, and every use of `params`, `request`, `parameters`, or `path_parameters` has to be on the list of reads that the controllers already use.
Any other use keeps every key untyped.
The Ruby of an ERB template is what stands in its tags, and the Ruby of another handler's template, as Slim's, is what the handler compiles it to.
A template with no Ruby to read that names the params counts as a write.

Three places that nothing read are read now: a template in `render inline: "..."`, a helper module outside `app/helpers`, and a view path that the app adds.

## Measured

On Lobsters, Writebook, and Campfire the signatures are the same, byte for byte, before and after (18, 10, and 0 typed controllers), so no typed call is lost.
On CodeTriage none of the 31 Slim templates and no helper counts as a write.
Before the handler was asked for the Ruby of Slim, six of its templates did, and every key there would have been lost.

## A template given as a text

Options travel: `render` takes `inline:` from a hash that a method gives, from a splat, or under a key in a variable, and `type:` hands the text to another handler than ERB.
So the word `inline`, as a symbol or a string, now counts as a write wherever it stands.
Two places are left out: a render that spells the template and all its other options and leaves it to ERB, whose text is read, and the value of `disposition:`.
None of the four apps has another one.

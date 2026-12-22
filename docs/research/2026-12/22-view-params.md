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

## The app outside its views

Four more forms went past the check above, and one rule each closes them.

- The word `inline` leaves a hash that spells it as `disposition:`. It is left out now only as `disposition:` of a call of `send_file` or `send_data` on self, in a class or module that the dispatched controllers inherit from or include, where the booted app says that both methods are Rails' own and no text of the app defines or names them.
- An app can register another handler for ERB, at the boot or in an action, and the text of a template then says nothing. The booted app has to hold Action View's own handler with Erubi, and no text may name what changes it. A template given as a text is no longer read at all, so `render inline:` keeps every key untyped.
- An initializer gives every view a method through `ActiveSupport.on_load(:action_view)`, with a block or with a module of `lib/`. The files under `config/` are held to the reads that a helper is held to. So is each file outside `app/` that defines a method of a view or of a controller, which the booted app names.

The 78 probe rows, each with Steep or scarp on a booted shop, held 12 wrong types before and hold none after.
A controller that sends a file inline keeps its keys.
On Lobsters, Writebook, and Campfire the same keys are typed as before (42, 20, and 0), and so are the same calls.

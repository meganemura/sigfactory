# The type of a route's key is withdrawn

`params[:id]` read as a `String` where every route that reaches the read gives `:id` as a required segment of its path.
The router does put a String there, and the gem read the app's files for anything that may write another value before the read.
The gem no longer gives this type, and the read stays untyped.

## Why no further rule

Six rounds of counterexamples each added a rule on what a file may hold.
After the last one, seven more forms gave the Integer 1 for a read typed as a `String`, and they share no form:

- A constraint of a route, as a lambda or as an object of `lib/`, writes `path_parameters` of the request it is handed.
- A subscriber of `start_processing.action_controller` writes the request of the payload.
- An action adds a view path outside `app/`, or a resolver of the app gives a template from a text.
- A service or a component of another autoloaded folder is handed the controller or the view.

A request is an object that any code may write once it is handed one.
The rule asked whether each file is harmless, so it was right only if it found each file that runs, and the running app decides that.

## What it costs

With types from bodies on, 24 calls of Lobsters lose their typed receiver (2,631 to 2,607 of 5,535), one of Writebook (582 to 581 of 1,480), and none of Campfire, which had no such key.
Six of the 24 are calls on the words of a split text, and eight are calls on the record that a finder gives for the key.

The seven cases stay in `test/probes/route-parameters`, beside the earlier ones, so a later rule meets all of them.
It can come back when it reads who writes the request, and not which files look harmless.
The code that read the routes stays in the gem for now, and no contract asks for it.

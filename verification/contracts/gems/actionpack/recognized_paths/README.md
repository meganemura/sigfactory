# Recognized paths

The parameters that a route gives a path, `Rails.application.routes.recognize_path("/orders/1")`.

## What the gem ships

`recognize_path` gives `::Hash[untyped, untyped]`, and raises where no route takes the path (`gives`).
The keys are Symbols, but for a default or an extra that the application writes under another key, so the type names no class of them.

## What it stands on

- The marker lines of `stands_on` in the locked Action Pack: `recognize_path`, the walk over the routes that match, the Hash that the router merges for each, and `path_parameters=` with the methods that hand the same Hash back.
- `recognized_paths_conformance.rb` asks a route set of its own for a path with a key, one without, one of an engine, and one that no route takes.

## What it assumes

- No constraint of a route writes the path parameters of the request it is asked about.

## What Lean proves

`RecognizedPaths.lean` models the walk, with engines that hold routes of their own.

- `recognized_is_a_hash`: the outer call gives a Hash or raises, never nil.
- `agrees_sound`: the checker that `certify` asks about takes a run only where each call ended as the model says.

# The verb of a request

What code asks of a request's verb: `request.get?`, `request.post? || request.put?`, `request.head?`.

## What it writes

Each of the eight questions gives `bool`: `get?`, `head?`, `post?`, `put?`, `patch?`, `delete?`, `options?`, `trace?`.
`link?` and `unlink?` stay as they were: Rails knows neither verb and raises for a request that has one.

## What the gem ships

One type for each question (`gives`), on `Rack::Request::Helpers`, which `ActionDispatch::Request` includes.
Each stands on its own body, which compares `request_method` with a String constant, and on the two methods of `ActionDispatch::Request` that give the verb: `request_method` hands the env's verb to `check_method`, which raises unless Rails' table of verbs holds it. The keys of that table are Strings.

A class of the application that defines one of these methods itself declares it in its own skeleton, which hides the module's.

## What it stands on

- The marker lines of `stands_on`, and the reviewed bodies of the ten methods.
- `request_verbs_conformance.rb` asks all eight questions of a request of each verb, and says whether each answer is `true` or `false` itself. It also sees that Rails refuses `:GET`, `1`, and an object as a verb.

## What it assumes

- Nothing replaces `==` of a String.
- A `Rack::Request` that code makes itself, with no Rails, holds a String under `REQUEST_METHOD`, as Rack's specification asks.

## What Lean proves

- `a_question_gives_a_bool`: for every verb that Rails hands on, a String or nil, each question gives true or false.
- `true_for_its_own_verb`: a question is true exactly for the verb of its name, so two are never both true (`never_two`).
- `agrees_sound`: the checker that `certify` asks about one run holds the questions that gave true for each verb to the comparison, and each written return to `bool`.

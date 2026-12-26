# GitHub responses

What GitHubBub gives an application that asks GitHub: `GitHubBub.get("repos")`, `GitHubBub.valid_token?(token)`, `response.last_page?`.

## What the gem ships

- `get`, `head`, `post`, `put`, `patch`, and `delete` of `GitHubBub` get `(*untyped args) -> ::GitHubBub::Response`.
- `GitHubBub.valid_token?` gets `(untyped token) -> (::GitHubBub::Response | false | nil)`: the response itself, false for the status 404, and nil for any other failure.
- `GitHubBub::Response#last_page?` and `#first_page?` get `() -> bool`.

What stays untyped: `json_body`, which is what the answer holds, and `status`, `body`, and `headers`, which give what was put in the response, whatever it is.

## What it stands on

- The bodies in `by:` of each type. Each request goes through `GitHubBub::Request#wrap_request`, whose value is `RETRIES.times.retry { Response.create(yield) }`, with `Enumerable#retry` of the rrrretry gem.
- The gate `retried_requests`. `retry` gives false where there is no element, and an initializer can set `RETRIES`, so the types of the requests stand only where the booted application holds an Integer above zero there. Elsewhere they stay untyped with that reason.
- `git_hub_responses_conformance.rb` runs on the archives. Excon answers from memory, so nothing leaves the process. It sends each kind of request, checks a token for the statuses 200, 404, and 500, and asks four responses for their page.

## What Lean proves

`GitHubResponses.lean` models the tries as a list of values and errors.

- `a_request_gives_a_response`: with at least one try, a request that returns gives a value of the block, which is a response.
- `no_try_gives_false`: with none it gives false, which is why the gate is there.
- `token_is_never_other`: a token check gives a response, false, or nil.
- `requestsAgree_sound` and `tokensAgree_sound`: the checkers that `certify` asks about one run hold what the conformance saw to that.

## What it assumes

- No file of the application gives the methods that this contract reads another body, or changes `GitHubBub::Request::RETRIES` after the boot.

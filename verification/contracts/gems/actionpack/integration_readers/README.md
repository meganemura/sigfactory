# Integration test readers

The runner creates a session and forwards missing names the session answers.
The contract names only `request` and `response`, on the runner itself, so an
integration test and a request spec group, which both include it, answer them. Each needs a live Ruby
attribute reader of the same name on the session. The runner's forwarding
methods and session creation must still have their reviewed bodies.

The conformance uses its own Rack application. It checks both names before
a request, after a request, and after a reset, and once more on a class that
only includes the runner. Both readers stay untyped in the generated RBS.
A response read before a request or after a reset can return nil.

For a read immediately after a request, the checker needs the generated
runner method, the corresponding public session helper, the response
factory and the copy from the same session. Some Rails versions generate
`get` and `post` in one loop. Others write each def separately. Check
the loop digest or the reviewed body of the active def, respectively. Each verb depends separately on the
helper that calls `process` with that verb. A replacement of either
helper invalidates that verb. A session or response replacement can
invalidate both. The contract assumes that hidden changes leave the
session and its response alone.

An earlier reset cannot supply the value read after a completed request.
The reviewed process body writes a fresh response before returning.
A reset between the request and the read rules out the rewrite, as does
a replacement of the session, the factory or the reader.

## What Lean proves

`IntegrationReaders.lean` models the runner's `method_missing` and `respond_to_missing?` over its session's public methods, the session that `@integration_session ||=` makes once, and what a request, a read, and `reset!` do to it.

- `answers_exactly_the_session_names`: the runner answers a name exactly when its session's public methods hold it, so the names the gem declares reach the session's methods.
- `one_session`: without `reset!`, every call reaches the one session the runner made first.
- `reads_follow_the_session`: `request` and `response` read what the last request of that session set.
- `all_response_reads`: for every sequence of requests, reads and resets, the runner returns exactly the responses recorded by tracking the last completed request since a reset. This only covers writes made by the session.
- `immediate_response` proves that, after any earlier calls and resets, a read immediately following a completed request sees that request. Applying this fact requires evidence that both sends reach the same runner and that nothing can replace its session in between.
- `nil_before_a_request` and `nil_after_reset`: before the first request and after `reset!` both are nil, so the reader alone cannot promise a response.
- `agrees_sound`: the checker that `certify` asks about one run holds the names the conformance saw answered to the names the gem declares.

# Capybara

Capybara's DSL on integration tests: `visit`, `page`, the clicks, `fill_in`, `select`, `check`, the matchers, `all`, and `text`.

## What it writes

Only where `test/test_helper.rb` includes `Capybara::DSL` directly in the body of `ActionDispatch::IntegrationTest`. Capybara's DSL is mixed in by the application's test helper, not by Rails, and an include inside a method or a condition adds nothing: the file does not settle whether the methods are there.

- `page` is a `Capybara::Session`.
- A click, `fill_in`, and `select` return the element they used. `check` and `uncheck` return that element or nil, because the label path can find the box already set.
- `has_content?`, `has_text?`, and `has_select?` are booleans. `all` and `find_all` are a `Capybara::Result`. `text` is a String.
- `visit` stays untyped, because it returns whatever the driver returns, and `within` stays untyped, because it returns whatever its block returns.
- Every other public method of the session, the element, the result, and the DSL, as the conformance listed them, is declared untyped, so the closed classes refuse none of them.
- `ActionDispatch::IntegrationTest` includes `Capybara::DSL`.

## What it stands on

- The marker lines of `stands_on` in the locked Capybara: the bodies of each method above.
- What the blocks of `stands_on` read from the class bodies, where no marker can name a method: the DSL's loop that forwards each of `Session::DSL_METHODS` to `page`, the session's `DSL_METHODS` as `NODE_METHODS + SESSION_METHODS + MODAL_METHODS` and its loop that forwards each node method to the current scope, and the aliases `within_element`, `click_on`, `find_all`, and `has_content?`. A file without its forwarding does not stand, and the run stops. A name whose alias the locked body does not write is left untyped.
- `capybara_conformance.rb` runs in the target's bundle (`on: :target`), where the shop holds no Capybara. It loads Capybara alone, drives `rack_test` against a one-page Rack app, and hands the contract what each call returned and the public methods of the four classes. Where the bundle holds no Capybara, or other files than the locked ones, it runs nothing and the contract writes nothing.
- The contract stops the run when a call returned another class than `OBSERVED` says.

## Why it is right

`Capybara.lean` gives each method the kind of its normal return (`result`), and a checker, `returns`, that accepts a written return only when it is that kind. `answers` says that a class that did not include the DSL answers none of these names, and that a name the conformance did not list is not answered.

`certify` in `capybara.rb` decodes the return of each typed DSL method from the written RBS and hands it to `returns`, and states that this run's DSL answers `visit` and not `visitt`.
`capybara_certificate_test.rb` shows that Lean refuses a return the RBS changed, and one the generator turned untyped.
`examples` accepts the calls the conformance ran and refuses `visitt`, a `fill_in` without `with:`, a `visit` with two arguments, and two wrong result types.

## What it assumes

- No code replaces the library constant used by `page` under a hidden name. Visible replacements withdraw the type.

- The test helper includes `Capybara::DSL` in `ActionDispatch::IntegrationTest`.
- The returns are those of `rack_test` for the locked Capybara.
- `visit` returns the driver's result and `within` returns its block, so both stay untyped.

The contract describes only `Capybara::DSL#page`. It checks the
installed method and `Capybara.current_session` against their reviewed
bodies. It assumes the pool and any explicitly selected session hold Capybara sessions. It does not include
the DSL in a test class. The application must already do so.

The lookup must still use the reviewed pool and selected session readers.
A nested Capybara constant in the DSL, its enclosing module or the
singleton class can change lookup while leaving both method bodies
intact. Such a binding withdraws the type, as does a replacement of the
session constructor.

A shared context can define a reader on an example group after boot.
A reader on the example group's base class or a configured module can
also answer before the DSL. The generated contract withdraws its result
when it sees these competing definitions.

For a plain Minitest suite the writer can keep the session result when
Rails test help and Capybara's Rails integration are loaded, the tests
include the DSL directly, and the reviewed methods still hold. It
checks for competing readers, indirect mocks and session switches.
An attribute reader on a separate application class rooted at Object
does not supply a reader to a test.

For RSpec the writer withholds the result even if all four reviewed
methods are present. A memoized helper in an outer group runs on the inner group's instance.
An inner `let`, named subject, method or mixin can therefore change the
answer to `page` inside an inherited helper. The same applies to
`expect`. A visible reference to `current_session`, `specified_session`
or `session_pool` also withdraws the session type, since code after boot
can replace a reader or write through the pool.

# Values that Rails holds: cookies, files, mail, keys, Action Cable

A contract may write a class for what these library methods give: `cookies`, its `permanent`, `signed`, and `encrypted`, `send_file`, `mail`, `Rails.application.key_generator` and `message_verifier`, and `ActionCable.server`. They rest on one named premise, that no code replaces a library's value under a hidden name. What an app replaces in plain sight takes the type away.

```bash
BUNDLE_GEMFILE= RAILS_ENV=test bin/rails runner <this folder>/held.rb    # in a booted copy of the shop
```

`held.rb` asks a booted Rails 8.1.4.1 for each value in 55 contexts (a Live controller, an API, a null session, a view, a controller test, two rotations), then replaces the values in 17 ways, and then hands a mailer's `process` 15 calls under 9 setups.

## What it gave

52 of the 55 have the stated class, two raise, and one is wrong: `cookies` of an Action Cable connection is a `TestCookieJar`, a Hash, in a connection test. A null session gives a class below `CookieJar`.
Each name that `CookieJar#each` hands its block is a String, whatever was written: a Symbol, a number, and nil all go through `to_s`.

## Conditions

1. **`process` in a mailer.** A call without an argument raises before the body: `process`, `process()`, `process(&run)`, `process { }`, `send(:process)`. These reach the body and count: a splat, and **any keyword** (`process(a: 1)`, `process(**given)`), which Ruby hands over as the first argument since the method takes none.
   A def of the name ahead of the library's makes every call count, also with a plain `super`: `def process(name = :welcome) = super` hands the default on. That holds for a mailer's own def, one of a module it includes, one that is prepended, and an alias.
2. **`cookies` is the controller's.** The one of an Action Cable connection has no type.
3. **The jar sits in the request's env.** `request.cookie_jar = x`, `set_header`, `request.env[...] =`, `request.headers[...] =`, `env.merge!`, and `add_header` all replace it, a middleware too. Each but the first spells `"action_dispatch.cookies"`, so that text anywhere in the app takes the type, as `cookie_jar=` does. So do the ways to replace the request itself: `self.request =`, `@_request =`, `set_request!`.
   `@permanent`, `@signed`, and `@encrypted` are a jar's own variables: `instance_variable_set` with one of them written out takes that one.
4. **`each` gives its block's caller the jar's own Hash.** `cookies.each { }[:c] = 1` puts a Symbol among the names. The names are String where no text uses what `each` with a block gives. Without that question, leave them untyped.
5. **`send_file` asks the response.** `self.response = x` with a class of the app's own that has a `send_file` takes the type. Nothing else in the 10 contexts changes it: an earlier `head`, a second file, an X-Sendfile header, a subscriber.
6. **`message_verifiers[name] = x`** takes `message_verifier`, and so does a def of `message_verifiers` or `key_generator` in the Application class. `generate_key` gives a String for every salt and size.
7. **`ActionCable.server`** is one object for the process. An `instance_variable_set(:@server, ...)` on the module takes it, and a gem that puts another `server` ahead is seen by the boot.

## The routes of the application and the helpers of a controller

`links.rb` ran in a booted shop on Rails 8.1.4.1, and `link_uses/` through `check` with the types written by hand, on 501d331e1.

`Rails.application.routes.url_helpers` is one module for the life of the process, with paths or without. Each `x_path` and `x_url` gives a String or raises: `direct` with a block that gives a String, a Hash, parameters, an Array, or a model gives a String, and one that gives nil, a number, a URI, or a symbol raises. A text that is marked safe gives a String of a class below String.

1. The module answers `_routes`, `url_options`, and `optimize_routes_generation?` too. Without them right code gets three errors.
2. The type stands where the booted module answers each name from the route set's own two modules, and no text that runs later defines, prepends, or extends on the module, its singleton class, those two modules, or the route set. A route helper that a helper module of the app overrides is no such place: it is ahead in a view, not here.
3. A route set class of the app's own (`config.route_set_class`) with a body for `url_helpers` or `generate_url_helpers` takes it away. `Rails::Engine::LazyRouteSet`, which Rails sets in development and test, holds.

`SomeController.helpers` is an `ActionView::Base` with no controller: the route helpers, `params`, `session`, `flash`, `cookies`, and every method that `helper_method` writes raise there. Two do not:

4. `controller` and `request` give nil. They are untyped in a view today. A type for them in a view has to hold nil once the helpers of the class have the view's type.
5. In a method of a controller, `helpers` gives the view of the class of the object, which may be one below. A helper module that only the class below names may answer a name in place of the one the checker reads. Where the module is the app's, the reader of later answers takes the type away; a module of a library needs the same question, which the facts can answer: the first to answer a name has to be the same in the view of every controller below.
6. `helpers`, `view_context`, `view_context_class`, and `_helpers` of the app's own take it away, on the class and on the instance.

Right code with 30 uses of the module and 29 of the helpers gets no new error, but for the three of 1.

## Replacements in plain sight, one shop a form

`replaced_cases.rb` holds 62 forms: a replacement, or right code that only looks like one. Each runs in a booted shop of its own.

```sh
NAMES=1 ruby replaced_cases.rb                       # the names of the forms
ONLY="cookie_jar=" bundle exec bin/probe replaced_cases.rb
```

A text pattern for `cookie_jar =` or for the name of the header misses a multiple write (`request.cookie_jar, b = pair`), `request.cookie_jar &&= x`, and a name in two literals (`"action_dispatch" ".cookies"`). Read the write and the string from the syntax tree.
The block of a `direct` route runs with the module itself as self, so `define_singleton_method(:order_path)` in it changes what `url_helpers.order_path` gives.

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

# May a gem's method on a controller change the parameters without naming them?

## What is unsure

A key of a route is a String, and a value of a request has one of a few classes, as long as nothing writes another value there.
A gem may give every controller a method that does, such as `param! :day, Date`, which writes a Date under `params[:day]`.
Such a method names `params`, so sigfactory finds it in the gem's file.

A gem's method can also hand on the whole request, or run an action itself:

```ruby
Reporter.notice(request.env)
SessionsController.action(:new).call(request.env)
```

The first may write under any header.
The second runs an action whose own route has not been asked, so a key of that route may be missing.
Gems that report errors and gems that sign users in do these things.

## What the code does now

`RequestWrites.every` counts each place of such a file that names the parameters, and none that hands on the `env` or runs an action.
This is the wide side for these two forms: they rest on the premise that the types of values a library holds rest on, that no library replaces one under a name it does not write.
In the app's own texts both forms take the types away.

## Size

Counting both forms would close every key of an app with Devise (`failure_app.rb`) or with Sentry (`controller_methods.rb`), which is two of the four applications measured on 2026-12-24.

Read on 2026-12-31, from the gem versions those locks name: Devise 5.0.4, sentry-rails 7.0.0 and 7.3.0, sentry-ruby 7.0.0 and 7.3.0, and warden 1.2.9.
In the `lib` trees, a call that passes the whole `request.env` or `@request.env` occurs twice in Devise 5.0.4, once in each sentry-rails, and not in sentry-ruby or warden.
`Devise::FailureApp` writes `PATH_INFO`, and on one branch `SCRIPT_NAME`, into the request, then calls `recall_app(...).call(request.env)`.
`recall_app` calls `controller_klass.action(action)`.
The OmniAuth failure proc writes `env['devise.mapping']` and calls `controller_klass.action(:failure).call(env)`.
Neither of those writes names `params`, and neither writes `action_dispatch.request.path_parameters` or `action_dispatch.request.parameters`.
`PATH_INFO` is the path the router reads, so the recalled action can see another path than the one the original request named.
sentry-rails passes `request.env` to `Scope#set_rack_env`, and that method stores the env and writes nothing back into it.
warden's `lib` does not pass `request.env` on.

## What would settle it

A reading that follows `request.env` into the method it is handed to, or a list of gem bodies that a person read, as `EveryAnswer::REVIEWED` is.
The bodies above are a start of that list.
A rule that keeps the types has to say that a write of `PATH_INFO` before another action runs is a change of the path, even when the text never names the parameters.

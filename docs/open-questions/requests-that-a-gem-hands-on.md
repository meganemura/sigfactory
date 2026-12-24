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
Gems that report errors and gems that sign users in do these things, and none that was read changes a parameter there.

## What the code does now

`RequestWrites.every` counts each place of such a file that names the parameters, and none that hands on the `env` or runs an action.
This is the wide side for these two forms: they rest on the premise that the types of values a library holds rest on, that no library replaces one under a name it does not write.
In the app's own texts both forms take the types away.

## Size

Counting both forms would close every key of an app with Devise (`failure_app.rb`) or with Sentry (`controller_methods.rb`), which is two of the four applications measured on 2026-12-24.

## What would settle it

A reading that follows `request.env` into the method it is handed to, or a list of gem bodies that a person read, as `EveryAnswer::REVIEWED` is.

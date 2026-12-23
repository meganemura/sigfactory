# What a method of Rails asks of a value handed to it

`asked.rb`, run in a booted app, calls each method with about 90 values and several forms of the other arguments, and prints each value that the call took although the stated type leaves it out.
A value that answers all but one method of the type shows whether that method is asked at all.

```sh
bin/rails runner asked.rb
```

## What it showed on Rails 8.1.4.1

> `redirect_to` also takes an object with only `to_str`, such as `URI("http://example.com/")`: its first branch is `Regexp#===`, which asks for `to_str`.

> `redirect_to`, `link_to`, and `button_to` also take an object with no `to_model` where the routes hold `resolve("ItsClass")`. The names are in `Rails.application.routes.polymorphic_mappings`.

> A required place of a route helper raises for nil, true, and false, whose `to_param` answers no `empty?`, so it does not take any value. It asks for `to_param`.

> A controller resolves `status:` in `_normalize_options`, before a renderer of the app reads its options. A controller that defines `render` or `_normalize_options` itself can take the status out first.

> `sanitize` reads the sanitizer from the class of the view, and each view class can hold another one.

## Right calls in an app

`right_calls.rb` writes a method for each of these places into a copy of the shop, with a call for each value that Ruby lets through (`run` prints them, `write` takes that list). `sigfactory check` with `SIGFACTORY_INTERFACES=1` may report none of them. Where a value's type does not show what the method asks for, as for a `SimpleDelegator` around a record, the parameter has to stay `untyped`.

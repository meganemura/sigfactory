# Values of a request under a key

What a value under `params[:k]` can be, asked before a rule gives a parameter that is handed one the union of String, Integer, Float, true, false, nil, Array, `ActionController::Parameters`, and `ActionDispatch::Http::UploadedFile`. Ruby 3.4.10, Rails 8.1.4.1.

- `SIGFACTORY=<checkout of main> ruby ask.rb`: which forms `RequestWrites` counts.
- `GEMS=<unpacked gems> bin/rails runner real.rb` and `real_tests.rb`, in a copy of the fixture shop with its schema: the value of each form in real requests, in controller tests, and behind a gem's middleware. The gems are rails_param 1.3.1, apollo_upload_server 2.1.8, and graphql.
- `GEM=<unpacked rails_param with a gemspec> ruby write_gem_cases.rb DIR`: cases of `bin/probe` for the rule on route keys.

## What no reading of the app's writes finds

- **A write below a key.** `params[:order][:placed_on] = Date.current` makes `params[:order][:placed_on]` a Date. `RequestWrites` passes 16 such forms, since a route key has nothing below it: `||=`, `require`, `dig`, `merge!`, `reverse_merge!`, `transform_values!`, a local, `tap`, a helper that is handed `params[:order]`, a multiple write, and, once the key was read, `fetch`, `slice`, `dup`, `except`, and `merge`, whose copies share the object below.
- **Parameters that are no request's.** `ActionController::Parameters.new(user: user)[:user]` and a parameter or local named `params` that holds `order_params.merge(user: user)` have the same class and hold anything.
- **A gem.** `param! :id, Integer` of rails_param writes the coerced value into `params`: Integer, Date, BigDecimal, Symbol. The app's text names no `params`. The middleware of apollo_upload_server puts an object of its own class, a Delegator, where the file was.
- **A route.** `get "x", to: "x#show", kind: :big` gives a Symbol, with no word `defaults`.
- **A test.** `post :show, params: { k: 3 }, as: :html` hands the object over as it is.

## Wrong on main

`m_param` and `m_param_transform` of `write_gem_cases.rb`: `params[:id]` of a route key is written `::String` in an app that uses rails_param, and gives an Integer in a real request.

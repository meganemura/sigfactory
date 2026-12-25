# A callback's method and the routes of its actions

A rule on paper: a read of `params[:id]` in a concern's method that only `before_action :m, only: [...]` runs asks the routes of these actions alone, as main does for a method of the controller itself. `ways_shop_cases.rb` runs the method from `create`, whose route has no `:id`. Ruby gives nil in each form (truth.rb of `../views_and_cycles/`; the two `by_the_environment` forms with `RAILS_ENV=production`).

| Form | main 0ba2d1b6e, method in the controller | What closes it |
|---|---|---|
| `Loader.new(self).load("good")`, where Loader sends `"set_#{name}"` | String: wrong | a send of a computed name on any object, in any text, unless its text can't spell the name |
| `tap { \|page\| page.send(...) }` | String: wrong | the same |
| `self.action_name = "show"` in an earlier callback, or `def action_name` | String: wrong | a write or a def of `action_name` in any text |
| `only:` that asks `Rails.env`, or a second callback line under `unless Rails.env...` | untyped: right | the booted chain is the one of development: read the lines of the text too, and take only a literal list on a line with no condition around it |
| `run_callbacks(:process_action)` in the controller | untyped: right | count it as a run of every callback |

The method in a concern is untyped in all forms on main.

## Built

At 513225b40 a method in a concern has the key where nothing but callbacks runs it and the routes of their actions give it. `ways_shop_cases.rb` now hands `params[:id]` to a second method, whose parameter is what is judged, since the result of a method that only a callback runs may be `void`. Read there with scarp: no form above is wrong, in the controller or in a concern, and both `right` forms keep `::String`.

`more_ways_shop_cases.rb` has 47 more ways: the method reached by an alias, a method object, a list of names, a layout, a view, or `rescue_from`; the line of the callback in a loop, in `with_options`, in the controller, with a constant or with nil; another controller, a child, a route with no key, an optional key, `:action` in the path, a mounted action; params changed on the way. None is wrong. `only_empty` never runs the method and is not counted.

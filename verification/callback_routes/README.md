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

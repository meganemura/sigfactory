# Can the check read an app's tests, scripts, and configuration without a setting?

## What is unsure

`sigfactory check` reads `app/`, `lib/`, the templates, and `db/` on its own.
It reads `test/` and `spec/` only with `Sigfactory.check_tests = true`, and `config/`, the Rake tasks, and the other scripts only with `Sigfactory.check_scripts = true`.
The goals want both read: a call that nobody reads is a call that a rename cannot see.
They also want every line of the check to be a real fault, and today most of the lines these files bring are not.

```ruby
# test/controllers/orders_controller_test.rb
sign_in customers(:ada)          # a helper of a gem that sigfactory does not type yet

# config/routes.rb
resources :orders                # sent to the mapper by the block of `draw`
```

One setting with a list of folders would hold the same question in another form, so it was not made.

## What the code does now

Both stay settings and start off (`Sigfactory.check_tests` and `Sigfactory.check_scripts` in `lib/sigfactory/reflect.rb`).
`sigfactory checked` reads all of these files whatever the settings say, so a rename tool sees their calls.
With `infer_types` on, the calls in these files count for the types that sigfactory writes, whatever the two settings say, since a test that passes a string to a method says as much of its parameter as `app/` does.
The settings decide only whether the check says what is wrong in them.
`check_db` and `check_templates` already decide by themselves, and their settings only turn them off.

## Size

Lines of `sigfactory check --no-baseline` at 35823bcb9, with `infer_types` on and scarp:

| Application | Neither | With `check_tests` | With `check_scripts` |
| --- | ---: | ---: | ---: |
| CodeTriage | 73 | 127 | 157 |
| Writebook | 40 | 132 | 229 |
| Campfire | 130 | 303 | 476 |
| Lobsters | 181 | 414 | 618 |

With the tests, 476 of the 611 new lines say that a type has no such method.
With the scripts it is 700 of 1,090, about 300 of them on the calls of the routes file (`get`, `post`, `resources`, and the like), and 207 are constants that are not found.

## What would settle it

The new lines read one by one, and none left that is not a fault.
Then the folder is read on its own and its setting goes.
The helpers of the test libraries and the constants of the scripts are the largest groups to start from.

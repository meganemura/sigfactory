# Values of the application

`Rails.root`, `Rails.public_path`, `Rails.env` and `ActiveModel::Errors#full_messages` have types that stand on Rails' own bodies. `shop_cases.rb` puts code beside a read that gives it another value, one booted shop a form.

```sh
bundle exec bin/probe --checker scarp verification/application_values/shop_cases.rb   # ONLY="in? of a string" picks a form, NAMES=1 lists them
```

## Conditions

1. **A question of `Rails.env` stands on the comparisons that made its answer.** `initialize` keeps `env == default` and `in?(LOCAL_ENVIRONMENTS)`, and `in?` gives what `include?` gives. So `test?` gives a bool only where `String#==` is Ruby's, and `local?` only where `in?` is Rails' for a `String` too, not for `Object` alone, and `Array#include?` is Ruby's.
2. **A method that makes an object stands on `new` of its class.** `Rails.env = "x"` gives what `EnvironmentInquirer.new` gives, and `Rails.env.class` reaches that class where no text names it.
3. **A configuration made by hand holds the root it was given.** `Rails.application.config.class.new(nil)` raises, so only the configuration of an engine does this, and an engine's `config` has no type.

A stub of a test (`Rails.stub(:env, ...)`) also gives another value. The premise on values of a library covers it, since a gem defines the method under a name it was handed. For the application's own methods, see `docs/open-questions/methods-a-test-stubs.md`.

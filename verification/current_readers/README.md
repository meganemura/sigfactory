# Readers of CurrentAttributes: ways to the store that no writer shows

`FORMS=<this folder> ONLY=<name> bundle exec bin/probe reader_shop_cases.rb` boots one shop a form; `rails runner real.rb` in a copy of the shop gives the values.

Conditions found:

- A block given to `after_reset` or `resets` from outside the class runs on the one instance, so `@attributes` in it is the store.
- `setup` and `before` drop a value only in a test; a method of the app with such a name gives it.
- `delegate :store, to: :reset` in the class makes a writer by key.
- `instance_values["attributes"]` gives the store.

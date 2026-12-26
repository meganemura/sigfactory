# Another `expect` ahead of RSpec's

The contract `rspec-expectations/expect_targets` types `expect(value)` in a group.
Each file here puts another `expect` in front of it, and Ruby gives 1 for `expect(1)`.

```sh
bundle exec bin/probe --checker scarp verification/expect_targets_attacked/shared_context_shop_cases.rb
```

At e14e331b0 both are a HOLE with scarp and with Steep: `::RSpec::Expectations::ValueExpectationTarget`.
Before the contract both were untyped.

- `reopened_shop_cases.rb`: `class RSpec::Core::ExampleGroup` with a `def expect`.
- `shared_context_shop_cases.rb`: `config.include_context` of a shared context with a `def expect`.

Other ways that were tried take the type away as they should: a def, a `let`, an `include`, or an `extend` in the group, `config.include`, `config.prepend`, `config.expect_with :minitest`, `define_method`, `alias_method`, and `prepend` on `RSpec::Matchers`, and a def on `Kernel`.

The contract stands only where the booted app has loaded rspec-expectations.
The shop loads it in no boot of its own, so each file requires it in `config/application.rb`, and without that line `expect` is untyped.

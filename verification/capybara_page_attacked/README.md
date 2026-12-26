# Another `page` ahead of Capybara's

The contract `capybara/capybara: Capybara::DSL#page` types `page` as `Capybara::Session`.
`forms.rb` has 97 ways to put another reader, or another session, in front of it, and two controls that stay typed.
Each runs in a booted copy of the shop with Capybara 3.40.0 and Ruby 4.1.0: Ruby says the class of the value, and `sigfactory rbs` says the type of `shown`, a method or a `let` that calls `page`.

```sh
BASE=SHOP_COPY WT=CHECKOUT SF_BUNDLE=GEMS ruby -W0 run.rb forms.rb "inner"
```

At 644336fb2, 14 forms give a wrong `Capybara::Session`, with scarp and with Steep. Before the contract, `page` had no type.

- **A nested group answers `page`** (`s inner let`, `s inner let of a record`, `s inner subject`, `s inner def`): the outer group has `let(:shown) { page }`, and a `context` in it gives `page` with `let`, `subject`, or a def. An `attr_reader` in the inner group takes the type away as it should.
- **`Capybara.current_session` is replaced** (`m current_session def`, `define`, `prepend`, `m class << Capybara`, `m singleton_class define`). Only the def written inside `module Capybara` takes the type away.
- **The session is another object** (`m pool def`, `m pool write`, `m specified def`, `m specified write`).
- **`module RSpec::Rails::FeatureExampleGroup` with a `def page`** (`s feature group def`). An `include` there takes the type away.

The other forms are right: a def, an attribute, a delegate, or a module on the test class, its superclass, a module of a module, `ActionDispatch::IntegrationTest`, or the DSL; one object's own method; a stub with rspec-mocks; `Capybara::Session.new`; and modules and shared contexts that `RSpec.configure` adds in 20 spellings.

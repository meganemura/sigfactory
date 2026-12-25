# What `RSpec.configure` mixes in from a loop or a condition

`config.include Signing` in the block of `RSpec.configure` reaches the classes of RSpec's groups alone, so a library's method of the same name keeps the type that its body gives. The rule reads such a call in a loop, a condition, or a block too.

- `blocks.rb`: 29 bodies of the block, in a second: the calls that the rule takes for RSpec's. Run it with `bundle exec ruby -Ilib blocks.rb` from a checkout. Where `config` is another value (a parameter of a block or a lambda, a block's own local, `for`, a pattern, a rescue, a named capture), none is.
- `forms.rb` for `shop_groups.rb` here, a copy of `constant_elements/shop_groups.rb` that also loads the configuration and opens one group, so that the module is really mixed in.

At 4abad3d3e no form gives a wrong type, and the four right ones keep theirs but for the loop over a list of modules, which names no module. In `forms.rb` the module reaches the library's class by a Binding, by the argument itself, by a `configure` of the project (a def, a definer, a prepended module), and by a `Configuration#include` of the project.

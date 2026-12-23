# Parameters of the methods that helper_method writes

Run from a checkout of the commit, in its bundle. `ruby run.rb [FORM...]` writes one shop for each form and prints the parameters that the views' `hmtag` (changed by the form) and `hmplain` (the control) get. `ruby check.rb b0 b4 b7 b8 c9` renders a page that calls `hmtag(1, 2)` and runs `check` on the shop. `ruby delegate.rb` does the same for a `delegate`.

At commit 5ad139e3c7304830101525c230d03d88807c47ac with scarp, 40 forms, 32 right. `hmtag(1, 2)` runs, and the signature takes one argument, in these:

- `c9`, `d2`: `before_action { define_singleton_method(:hmtag) { |*s| ... } }`, and the same with a computed name. `delegate.rb` has it for a delegate, where `check` then refuses `order.badge(1, 2)`, which runs.
- `b7`, `b8`: the view gets another controller, by `assign_controller` or by a helper that defines `controller`.
- `b4`, `b5`, `e1`: a text mixes `DeskController::HelperMethods` or `_helpers` into another class's views after the boot. `b4` was run; `b5` and `e1` were not.

`b6` does not boot, so it says nothing.

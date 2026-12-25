# The nil of a page's variable

A page's `@parcel` has the type `Parcel | nil`, and every render of the page stands after a test of it. The rule reads the page without the nil. No written type changes, so a wrong answer makes the check silent where the page finds nil.

- `forms.rb`: the controllers. In all but the ones named `right`, some way may lead to the page of `show` with nil.
- `pages.rb` lets Rails run each one with ten queries, and says whether the page found nil.
- `texts.rb` asks the rule about each, with facts made by hand, in seconds. A row it marks is a candidate: the booted app may hold it.
- `shop.rb` runs the check on the candidates in one booted copy of the shop.

At c79a69747 the check is silent, and Rails gives nil, in these:

| what | forms |
| --- | --- |
| a call that may not run counts as a test | `call_in_params_write`, `call_in_op_write_set`, `call_in_index_write`, `call_in_call_write`, `call_in_safe_argument`, `call_in_safe_chain`, `call_in_for`, `call_in_defined`, `call_in_flip_flop` |
| the action under another name has no callback | `aliased`, `aliased_method` |
| a prepended module answers for the callback | `module_overrides` |
| a write in `ensure` | `ensure`, `ensure_begin` |
| `helpers.render` ahead of the test | `helpers_render` |

Forms that override what a render goes through (`render_to_body`, `view_context`, and the like) hold every page of the app, so they run in a shop of their own, and there the variable is untyped.

`x ||= @parcel.name` is the form that real code writes.

At 20902c93c the fifteen forms above are refused. At 710cf6b54 a def of the controller's own in the place of one that Rails calls between the action and the page (`default_render`, `render`, `lookup_context`) is refused too. Still taken there, with nil from Rails: a def that stands under a condition (`between_under_env`, `conditional_wipe`), one on the object itself (`between_singleton_def`, `singleton_wipe`), and an `alias` (`between_alias_word`). Many `between_*` forms hold the control of a group as well, so run them one at a time beside `right_test`.

`shop.rb` also says what a helper gets for the variable in the page ("shown"). At a44d5b443 the page loses the nil where a method that Rails calls between the action and the page clears the variable (`between_by_helper`, `between_concern`).

# A controller's variable that a before_action writes first

Forms against the rule that a variable needs no nil where an unconditional
before_action writes it ahead of every read.

- `forms.rb`: a controller a form, all in one shop, with the odd form inside the controller or its concern. `real.rb` runs them and prints every class the read gave.
- `far.rb`: one shop a form, where the way to the early read stands in another file.
- `pages.rb`: the same for a page, a partial, and a layout.

Conditions found:

- A class made with `Class.new(HeldController) { skip_before_action :set_zone }` in a method is no controller of the booted app, and its macro has no receiver. The same holds for one that adds a callback ahead of the write.
- A file that the boot does not load, such as `lib/late.rb`, can open the class again and drop the callback, with `class HeldController` or with `class_eval`.
- A `SimpleDelegator` around a new controller calls the action by a bare name.
- `default_render`, `render_to_string` with no argument, `HeldController.render(:show)`, and `local_prefixes` run a page with no callback before it.

Trap: a form that closes every controller of the app hides the others, so look for the control in the same shop first.

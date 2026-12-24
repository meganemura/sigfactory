# Parameters of a private class method, and calls in blocks

- `forms.rb`: one class a form with a private class method, called with a String, and one way more to it with another value. `desk_cases.rb` hands them to `bin/probe`, `real.rb` runs them in a copy of the shop with the same files. Both need `FORMS=<this folder>`.
- `iterator_cases.rb`: an iterator of the app that runs its block on another object, with its name given by a definer, a delegator, or `method_missing`. `ONLY=N` runs one.

Conditions found:

- A library's module reaches a private class method on self though it does not stand in the class's line at the boot: one that code extends later (`Desk.extend(ActiveModel::Validations::HelperMethods)` calls `validates_with`), and one whose `included` block calls a macro (`include ActionController::Cookies` calls `helper_method`).
- In a block that runs on another object, self may be written as `(self)`, `itself`, a local, or the parameter of `tap`.

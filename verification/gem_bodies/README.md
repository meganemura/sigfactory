# Types read from bodies of gems, against what the booted app does not show

A trial reads a method with the types its caller hands on, and goes on into the bodies of the gems. What answers each name, each class's ancestors, and what constants and class variables hold come from one boot. These forms ask what happens where that boot does not tell the truth: another environment, a definition after the boot, a value written by code that is not read.

- `forms.rb`: 83 small programs, each with the place that is asked and the expression that gives its value. `a_` another environment, `b_` definitions after the boot or below the class, `c_` values of a CurrentAttributes, `d_` and `rd_` instance variables with a writer and with a reader alone, `e_` values that a class holds and changes.
- `ruby build.rb APP` writes them into a copy of `test/fixture/shop`. The reader looks a def up by its line, so each stands on a line of its own.
- `bin/rails runner real.rb` in that copy prints what Ruby gives for each form, one process a form. The `a_` forms run with `RAILS_ENV=production`, `DATABASE_URL`, and `SECRET_KEY_BASE`.
- `passed_self.rb`: the ways a view helper reaches an object that is no view, for the rule on a parameter that is handed `self`.

A type holds where the class that `real.rb` prints is one of its classes. `_control` forms have to get a type: without that, a run says nothing. All attributes have names of their own, since a reader that joins the writers of one name on any class hides the forms from each other.

Result on 2026-12-24, Ruby 3.4.10, Rails 8.1.4.1: the trial's reader in its strict form gives 63 wrong types, 12 right ones, and 8 untyped.

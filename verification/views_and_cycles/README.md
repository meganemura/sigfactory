# Views, callbacks, and cycles of variables

Attacks on the rules that type a page's variables, a partial's, a concern's callback, and cycles of instance variables, at 75f436462, compared with 80159f2bb. scarp only. **The run was stopped before its end**; what is left is listed below.

```bash
ruby truth.rb view_shop_cases.rb                 # what Ruby gives for each form, in a copy of the Shop
ONLY=drop_assign bin/probe view_shop_cases.rb    # one form a booted shop
SIGFACTORY_CHECKER=scarp LISTS=1 ruby random_cycles.rb CHECKOUT FOLDER SEED 10
```

## Wrong at 75f436462 and not at 80159f2bb

1. `run_layout_mailer`: a mailer that names a controller's layout (`layout "givens"`). The layout's variable is `Integer | nil`, and the mailer gives a String. The layouts of mailers and of controllers are counted apart, and one file can serve both. Before, it was untyped.
2. `drop_assign`: a page that calls `assign({ "given" => nil })` between `if @given` and the read. The type is `Integer`, and the read gives nil. Before, the guarded read was untyped.

## Wrong at both

- Another controller renders the page by a name the text does not give: `run_process`, `run_default_method`, `run_options`, `run_responder`.
- A mailer renders a controller's page by `template_path:` and `template_name:`: `run_mail_template`.
- `view_assigns` written by `define_method`, in the controller or in a module written in place: `run_view_assigns`, `run_view_assigns_module`. A plain `def view_assigns` is seen.
- A partial by a name in a value: `row_form_builder` and `row_form_builder_default` (a form builder's `@template.render(name)`, the likeliest of these in real apps), `row_tap` and `row_then` (the view as the parameter of `tap` or `then`), `row_attr` (the name written through `self.above =`).
- `module_cycle_cases.rb`: a module writes `@c` from the host's `@d`, and `@d` reads `@c`. `Results.waiting` looks for the row of `@d` on the module, finds none, and leaves the write out for good, so `@c` keeps the type of its other write. random_cycles.rb found it, and this is its smallest form.

`row_grown` and `row_replaced` (a name changed in place by `<<` or `sub!`) are wrong at 75f436462 and were not run at 80159f2bb.

## Holds

- turbo_shop_cases.rb: a partial that turbo-rails' broadcasts render has nil in its variables (4 forms).
- The other forms of view_shop_cases.rb.
- Cycles and changing lists: 58 random projects of 10 families, no wrong type but the one above.
- `bot`, tuple, and literal results with no switch: the cases of `bot_results/`, `literal_results/replaced_cases.rb`, `tuple_results/escape_cases.rb`, and `tuple_results/changed_cases.rb` (which was near its end), no wrong type.

## Left to run

- callback_shop_cases.rb from `cb_skip_reset` on (the first six forms hold).
- page_shop_cases.rb, all of it. Ruby's values were checked for 30 of its forms.
- `row_grown` and `row_replaced` at 80159f2bb.
- By reading only: flags with overloads, a spec's `assign`, the interfaces a template's line refuses, `filter` on a list or nil.

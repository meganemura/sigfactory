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

## The rest of 75f436462

callback_shop_cases.rb (31 forms) and page_shop_cases.rb (30 forms) give no wrong type. The control of a layout (`page_right_layout`) is untyped, so the forms that write before a layout show little. `row_grown` and `row_replaced` were wrong at 80159f2bb too.

## 581e0f1ed

The two new wrong types above are closed, and so are the partial forms and the module's cycle (random_cycles.rb, 16 more seeds, no wrong type).

Wrong here and not at 80159f2bb (layout_shop_cases.rb):

1. `template`: a mailer renders a controller's layout as its page, `mail { |f| f.html { render(template: "layouts/givens") } }`.
2. `drop_method`: a page calls `method(:assign).call({ "given" => nil })` between the test and the read.

A spec that is taken to render nothing (quiet_spec_shop_cases.rb, values from rspec-rails by quiet_spec_truth.rb). 11 of 12 ways give a page's variable the spec's String while its type stays Integer:

- a matcher calls a method of the view that no text writes as a call: `be_row` (`row?`), `have_row` (`has_row?`), `have_attributes(given_row: ...)`;
- a matcher is handed the view: `satisfy { |page| page.render(...) }`, `matcher`, `RSpec::Matchers.define` in a support file, a matcher class;
- the spec writes on a view of its own: `page = GivensController.new.view_context`, `page.assign(...)`, `page.render(...)`;
- a test class whose parent, in another `*_test.rb`, renders.

At 80159f2bb no spec's `assign` is read, so `attributes`, `own_view`, and `parent_test` are wrong there too (the other eight were not run there). At 75f436462 every spec's `assign` counts.

../chain_arguments/named_list_cases.rb: a list named by a symbol, a string, an index, or a value kept in the argument of a chain. The control is typed, and all 29 other forms are untyped.

## eb839a876

The three points at 581e0f1ed are closed: all of quiet_spec_shop_cases.rb and layout_shop_cases.rb give no wrong type, and their controls keep theirs.

A value of two classes at once (`A & B`): the checker takes a name that both define from the last member, so the order of the members is part of the type. The rule sorts them only to compare, and the written type keeps the order. two_classes_shop_cases.rb (7 forms, an association's extension that defines `size`) and two_classes_end_shop_cases.rb (10 forms that change a list first) give no wrong type. The second file prints the class of the value, so read the type beside it: bin/probe says HOLE for the text.

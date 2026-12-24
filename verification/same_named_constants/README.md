# Same named constants

A constant of the app whose name a library's class or module holds too: does the type that sigfactory writes hold what Ruby finds?

- `forms.rb` writes 28 shop cases, one per form, each beside a control. PRE_CONTENT_STRINGS stands in a module of Action View (a Hash there, a String in the app), SECONDS_PER_HOUR in ActiveSupport::Duration (an Integer there). Run it in an empty folder, then `bin/probe --checker scarp s`. `../passed_arguments/real.rb` prints what each form gives in the booted app: a library's value in 23 of them, the app's in 5.
- `written_picks_cases.rb` has 49 plain projects for a pick from a list written out (`[a, b].min`).

At commit b4cee0eb1cfa61074b8df96706f98e2c51d7f871, with scarp: no form has a wrong type. `plain`, which mixes nothing in, is a String, and right (the probe prints HOLE there, since each form states `:odd`). 25 forms are untyped; `singleton` tests nothing, since the `extend` in it takes the control's type too. `nested_reopen` and `class_eval_text` have no row, since sigfactory writes no result for those defs. The picks: 29 typed and right with scarp and with Steep, 20 untyped.

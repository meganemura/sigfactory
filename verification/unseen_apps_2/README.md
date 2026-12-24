# Rules that give types back in apps not seen before

Forms run against the head `5f9fc4cca` (rules 1 to 11 of its branch) and, where a type was wrong, against `main` at `fe2bf92ff`. Ruby gave each value first.

| File | What it runs | Result |
| --- | --- | --- |
| `sends_cases.rb` | plain projects: a macro with a rest parameter, a super behind `define_method`, a choice of names, a loop over a literal hash, a handed block, `prepend` as a word | one wrong type, `prepend_key` |
| `settled_name_cases.rb` | plain projects: a send whose settled name is one of Ruby's that replaces a method | 11 wrong types that `main` has not, one cause |
| `macro_shop_cases.rb` | booted shops: a concern's macro that a class gets by another way | 2 wrong types that `main` has not |
| `lasting_guard_cases.rb`, `lasting_guards.rb` | a variable tested, then made nil by a call: the type written, and what `check` says | none by this rule |
| `files_and_loads.rb` | the readers of a file's template and of a class's own `load`, asked on texts | the paths and the names below |
| `template_shop_cases.rb` | booted shops: a template or a deploy tool's file that calls the app, a template whose path changes | 3 wrong types, cause 3; none by a deploy tool's file |

## Causes

1. **The name a send is settled to may be `prepend`, `include`, or `extend`.** `{ prepend: Loud }.each { |how, mod| Crate.send(how, mod) }` gives the send its name from the key, and a key counts as no name of a method, so nothing reads the mix-in. With `include` and `extend` a list and a choice hide it as well: `Thin.send(big? ? :include : :extend, Loud)`. A settled name that mixes a module in has to count as the call it is.
   `main` has the two forms with a list (`%i[include].each { |how| Thin.send(how, Loud) }`, and `extend` on an object) wrong too.
2. **A macro held to the classes that have it, where a class gets it unseen.** `MacroCrate.class_eval("include MacroPriced; ...")` includes the concern in a string, and `MacroBox.method(:priced).unbind.bind_call(MacroCrate, name)` runs the macro on a class without it. A text with either (code in a string that mixes in, `bind` or `bind_call`) should let the macro count for every class.
3. **The path of a template may change after its one write.** `path = "config/tpl.yml"; path << ".erb"`, `sub!`, and `replace` change the string in place, and `config/../tmp/tpl.yml` leads to a folder whose files are not read. The path should be read only where the local goes to nothing but the read, and be made plain before its first folder is asked.
4. Notes: `OwnLoads` asks the class above by its last name alone, so `Import < ActiveRecord::Base` takes the `load` of the app's own `Shop::Base` for its own. A `load` that a `send(:remove_method, :load)` takes away still counts.

## The next heads

At 9658967b8, `settled_name_cases.rb`, `late_bound`, `late_class_eval_text`, `yml_added`, `yml_dots`, and `yml_replaced` give no wrong type: the three causes are closed.

At 18ed7767f, `sent_mixer_cases.rb` is untyped as a whole, the right form too, since a plain project never takes a module mixed into an unnamed value by its names. `sent_mixer_shop_cases.rb` asks the same in the booted Shop. Its values were checked in Ruby. Only `sm_right`, `sm_right_place`, and `sm_right_concern` were run; the rest, from `sm_hook` on, is left to run.

# A send of an unknown name whose first argument is a record

Devise's documentation shows `devise_mailer.send(notification, self, *args)`. The rule under review reads it as: any name, on the mailer class and the classes below it; nothing elsewhere. The reason is that Ruby's definers and evals refuse a first argument that gives no `to_str` or `to_path`.

The reason holds for a plain record. `forms.rb` runs the ways around it (Ruby 3.4.10, Rails 8.1.4.1):

| Form | What Ruby does |
|---|---|
| a record with `method_missing` that gives a String for any name, and no `respond_to_missing?` | Ruby asks it for `to_str`: `define_method` makes a method, `eval` and `class_eval` run the text, `load` looks for the file |
| a column named `to_str` or `to_path` | the same; `method_defined?` says false until the first record is made |
| `cattr_accessor` of a class above the mailer | `kept=` writes the variable that the other mailers read too |
| `class << self; attr_accessor` on the mailer | `own=` writes the record there |
| a public `attr_accessor` of the mailer's instances | `seat=` runs as an action and writes the record there |

By reading only: `Devise.mailer` set by a condition (`Rails.env`, `ENV`) is another class in production than at the boot, and a block given to the send runs with the class as self.

## The built rule, in a booted Shop

`line_shop_cases.rb` lays a gem with Devise's name and bodies beside a copy of the Shop and writes one form a run (`ONLY=<form>`); `../views_and_cycles/truth.rb` gives Ruby's value for each. Read at 29cea0e78 with scarp.

| Forms | What sigfactory writes |
|---|---|
| `right_*`: the plain line, Devise's documented wrapper, the line in `I18n.with_locale`, a page, a module's method | the right type (untyped on main at 0ba2d1b6e) |
| a record that stands for a text: `missing`, `attribute`, `late_attribute`, `extended`, `singleton`, `made_class` | untyped |
| a class method of the mailer that takes a name, a list, or a value behind the record: `given_name`, `macro_text`, `sent_name`, `list_literal`, `list_sent` | untyped |
| what a view answers: `own_to_s`, `own_to_ary`, `to_s_extended`, `expose` | untyped |
| what Rails or Ruby calls on the record: `before`, `delivered`, `write` | untyped |
| a private method that `Kernel` or `Module` holds: `tally_kernel`, `tally_module` | untyped |
| a private method of a module that the mailer's class is extended with: `tally_extended`, `tally_singleton`, `tally_late`, `tally_env` | **wrong**: `Integer` where the line hands it a String |
| `code_to_s`: a `to_s` that gives Ruby code, sent to `helper_method` | **wrong**, but the text of a record would have to be code; to be named, not guarded |

The wrong type has a cause that is older than the rule. For `LetterMailer.send(name, ...)` the parameters rule asks whether the receiver is an instance of a class that holds the method. A class that is extended with a module holds the module's methods itself, and `singleton(::LetterMailer)` is not among them. So `direct` and `direct_late`, which write the class out and need no Devise, are wrong on main too.

A query that names a column `to_str` (`select(name: :to_str)`, an Arel alias, SQL without AS) is no way in: the record answers `to_str` when it is called, but Ruby's own conversion finds no such method and raises.

At be132ad2f the module that a mailer's class is extended with is asked too. 37 forms ran again: 4 right, 32 untyped, and `code_to_s` as named above.

## Beside a gem that answers `is_admin?`

`late_module_cases.rb` adds a gem's `method_missing` to the record, as rolify's, and modules that code mixes in after the boot (`ONLY`; `PLAIN=1` leaves the gem out, for main). Read at 261cb8daf and 9bb79d20.

| Forms | 261cb8daf | 9bb79d20 |
|---|---|---|
| the module late adds a name of the record in the app's own text (`apart_*`) | **wrong** | untyped |
| a `method_missing` on Object, behind Rails' own (`behind`; wrong on main too) | **wrong** | untyped |
| the gem's own code does it when the app calls it (`gem_macro`, `gem_opens`; wrong on main too) | **wrong** | not changed: a premise |
| `Wide.send(:extend_object, record)` (`extended_by`; wrong on main too) | not run | **wrong** |
| a module with no name in a class below, through a hook, or through another module (`made_below`, `made_hook`, `made_through_labor`), `Module.instance_method(:include).bind_call` (`bound`) | not run | untyped |

The controls `right` and `right_deep` keep String.

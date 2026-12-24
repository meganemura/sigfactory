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

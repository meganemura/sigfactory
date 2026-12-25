# A hash given to self, and the attribute writers of other classes

A call that hands a record a hash of unknown keys keeps the attribute writers of the records it may reach open. A rule leaves the writers of another class out where the call (`new(**row)`, `update(row)`) is on self in a method of a plain class.

- `texts.rb` asks the guard of 56 texts, 10 seconds: `cd <sigfactory> && bundle exec ruby -Itest -Ilib <this file>`. `TYPED` means that the writer of `Box` keeps its type.
- `forms.rb` holds 35 shops in which the hash may reach the other record, for `run.rb` beside it, which prints what Ruby gives and the type of the attribute.

At 8f0967fb3 four texts are wrong: `build_box(row)` and `create_box!(row)` on self, and a second name of the class given by `Lid ||= Box` or `Lid, Two = Box, 1`. At 671b2b3a7 none is; the five that are typed there are right.

At fda096c2e, with no such rule, one shop is wrong: `Lid = Box; class Lid; def self.make(row) = new(**row); end`. The guard holds the text, but the checker finds no declaration of `Lid` and says that the call is on `Object`.

At 17ff115d6, and at 671b2b3a7, three shops on an association are wrong: `build_box(row)` on self, with a row from `JSON.parse`, and in a block. The checker types the call with the class of the caller, so the guard says that it fills no `Box`. `boxes.build(row)`, `boxes.new(row)`, and `first_or_initialize(row)` are right.

At 269615ef8 these three are untyped. `association_texts.rb` asks the guard of 33 more texts there. Of those typed, these are wrong: `with_options(class_name: "Box") { has_one :lid }` with no block parameter, a `has_one` with a computed name beside a plain one of that name in another class, and `has_one` by `send`, a method object, or a text, and `alias_association`. Options in braces or from a constant are no forms: Rails takes them for a scope. A class below is asked with its own family by the command.

At 0e7e8311f `with_options` without a parameter and the computed name are held too.

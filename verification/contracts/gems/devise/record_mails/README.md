# The mailer of a record

A model of Devise sends its own mails through `devise_mailer`, and Devise's README has an app write `devise_mailer.send(notification, self, *args)` to send them later.
The name is computed. Read alone, such a line may run `define_method`, `class_eval`, or `alias_method` on any class, and then no method of the app has a sure body.

Two facts settle what the line can define:

- `devise_mailer` gives `Devise.mailer`, the class that Devise's setting names.
- The first value is the record. Each method of Ruby's own that defines a method, mixes in a module, runs code, or loads a file takes a name, a text, a path, or a module there, and raises for any other object.

So the line runs none of those methods. A macro of Rails that makes a name out of the record, or out of the values behind it, makes the method on the mailer it is called on.
The gem then reads the line as one that may define any name on the mailer, on the classes below it, and on its `HelperMethods` module, and nothing elsewhere (`lib/sigfactory/rails/record_mails.rb`). It writes no type from this.

## What it stands on

- `devise`: the bodies of `Devise::Models::Authenticatable#devise_mailer`, `Devise.mailer`, and `Devise::Getter#get`.
- The booted app: the mailer's class, and that each class with Devise's `devise_mailer` is a model of Active Record with that very method, with no `to_str`, `to_sym`, or `to_path`, with no attribute of such a name, and with no `method_missing` ahead of Rails' own that may answer one of the names by which Ruby asks for another form of an object: each one there is read, and must hand these names on with a bare `super` (`Sigfactory::PassesOn`), as one that answers `is_admin?` does. One class that is not so leaves every such line as it was.
- The texts of the app, on each run: none defines or spells `devise_mailer`, each one that sets `mailer=` writes the name of the booted mailer out, and no definition after the boot may give the record or Devise one of these methods.
- What code may mix into the record after the boot, as `def self.widen = include(Wide)` does: Reflect looks at each loaded module whose name a text spells, and one that has any of the methods above, a `method_missing`, or a hook of its own counts, as does one that no text settles. Then the line stays as it was.
- `record_mails_conformance.rb` asks Devise for the class of its setting, and hands an object to each of the methods of Ruby in `METHODS`, alone and with a name, a text, and a module behind it.

## Boundary

- The line counts as a call of any method of the mailer everywhere else: the parameters of the mailer's methods are not typed from the other calls alone.
- The record has to be `self`, written in an instance method of a class or a module, in no block but that of `I18n.with_locale`, and the call takes no block.
- A class method that a gem gives a mailer could define a method elsewhere from what it is handed. That is taken as given (`assumes`).

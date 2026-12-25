# The modules that a class of mails has

`devise_mailer.send(notification, self, *args)` may run a private method of a module only where the mailer's class, or an object of it, has that module. `run.rb` puts the module there in another way than the booted app shows, one form a booted copy of the shop (`FORM=<name>`).

Several forms go in one shop as `FORM=right,<name>,<name>`, each with modules of its own. Where `right` is untyped, a form of the group holds the whole app: run them apart. `refused` does not boot.

At db757ac3 two forms are wrong: a page that extends the mailer (`in_a_page`), and a concern that gets its `ClassMethods` by `const_set` (`concern_const_set`). At d959bbc0 none is.

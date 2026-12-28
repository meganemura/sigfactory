0.3.0 typed the columns, associations, and queries of your models. 0.4.0 also reads your views, routes, and migrations, needs no RBS collection and usually no running database, and can work out types from the code of your own methods.

It also takes back types that did not hold in every case. After the upgrade, some values may be `nil` or `untyped` where 0.3.0 gave them a type. Start with [Upgrading from 0.3.0](#upgrading-from-030).

**A CI job that runs sigfactory in a Rails app needs one new line:** the environment variable `SIGFACTORY_ALLOW_BOOT=1`. Without it, the job stops with exit code 2.

### What is new

- **sigfactory asks before it starts your app.** Reading the models runs the app's code, so sigfactory asks once for each folder. `sigfactory allow` gives the permission and `sigfactory disallow` takes it back.
- **No RBS collection.** sigfactory takes the shape of Rails and of your other gems from the booted app. `sigfactory init` no longer writes `rbs_collection.yaml`. A collection that you have still works.
- **No running database for most apps.** With SQLite or PostgreSQL on Rails 8.1 or later, sigfactory reads the tables from `db/schema.rb` or `db/structure.sql`.
- **Views, routes, and migrations.** `sigfactory check` reads them by default and reports on the lines of the original files.
- **Tests and scripts.** `Sigfactory.check_tests = true` adds `test/` and `spec/`. `Sigfactory.check_scripts = true` adds initializers, Rake tasks, and scripts.
- **Types from your own code.** With `Sigfactory.infer_types = true`, sigfactory types the results, parameters, and instance variables of your methods from their code and calls. It also types Grape params, `ActiveModel::Attributes`, and GraphQL arguments. This is off by default.
- **Types for more of Rails and its libraries**, such as `params`, `flash`, `session`, `Time.zone`, `render`, `redirect_to`, strong parameters, mailers, and the records that FactoryBot builds.
- **What a clean check does not say.** `check` ends with how many places have a type and how many are `untyped`.
- **New commands.** `sigfactory stats` counts the typed methods and calls. `sigfactory assumed` lists what the types take for granted, and `Sigfactory.does_not_hold` takes back the types that stand on a sentence that is not true in your app. `sigfactory untyped --lines` lists the lines of RBS that would settle the most calls. `sigfactory rbs --since REF` shows what an edit does to the signatures. `sigfactory templates` and `sigfactory checked` write the checked texts for a rename tool.

### Fewer false findings

`sigfactory check` no longer refuses these:

- a call on a value that an earlier line, a guard, or a `before_action` shows not to be `nil`, in many more forms than before
- a column of a record that the code has just saved, where the table never holds `nil`
- a comparison or a difference of times of two classes, such as `Time.now - Time.current`
- a call that the checker refused only because an argument is `untyped`
- a call that stands on a gem's own signatures being incomplete, in an app that keeps signatures of its own, such as the ones rbs_rails writes

A value that may be `nil` and is called several times in one method is now one finding, with the later line numbers.

### Types that were wrong

These types were narrower than what Rails can give:

- The reader of an enum may give `nil`, since a stored value may have no name.
- `save` and `update` return `bool?`, and `save!` and `update!` return `true?`, since a callback can roll the transaction back.
- `delete`, `destroy`, and `<<` on a collection may give `nil`.
- A scope has the model's relation as its type only where its body is shown to give one. Any other scope is `untyped`, and `sigfactory untyped` says why.
- A polymorphic `belongs_to` no longer declares `build_`, `create_`, and `create_!` methods, which Rails does not define.

### Upgrading from 0.3.0

1. **Use Ruby 4.0 or 4.1.** The gem installs on Ruby 3.4, but nothing tests it there. It does not install on Ruby 3.3. It needs Steep 2.2, and so rbs 4.3 or later. Run `bundle update sigfactory`.
2. **Allow sigfactory to start your app.** Answer `y` at the terminal, or run `bundle exec sigfactory allow`. In CI and containers, set `SIGFACTORY_ALLOW_BOOT=1`; `CI=true` alone is not enough. The git worktrees of a repository share one permission, and a separate clone asks again. A gem with no `bin/rails` needs no permission.
3. **Update your RBS collection, or remove it.** With rbs 4.4, an older collection can stop the checker with an error such as `::Time.rfc3339 has duplicated definitions`. Run `bundle exec rbs collection update`. To go on without a collection, delete `rbs_collection.yaml`, `rbs_collection.lock.yaml`, and `.gem_rbs_collection/`.
4. **Take the facts out of git.** They are a cache now. Commit `sig/sigfactory/`, `.sigfactory/baseline.json`, and `.sigfactory/.gitignore`:

   ```sh
   git rm -r -f --ignore-unmatch .sigfactory/facts.json .sigfactory/facts .sigfactory/results.json
   bundle exec sigfactory rbs
   git add .sigfactory/.gitignore sig/sigfactory
   ```

   Expect a large diff in `sig/sigfactory/`. Without a collection it holds hundreds of new files, since sigfactory then writes the shape of the gems too.
5. **Move your own signatures out of `sig/sigfactory/`.** sigfactory now stops with exit code 2 when it finds a file there that it did not write. It removed such a file before.
6. **Correct signatures that name a relation.** A query on a model now returns `Order::ActiveRecord_Relation | Order::ActiveRecord_AssociationRelation`, and a query through an association returns `Order::ActiveRecord_AssociationRelation`. A signature of yours that says `-> Order::ActiveRecord_Relation` for such a method is refused until it names both.
7. **Look at what `sigfactory check` prints**, then run `sigfactory baseline`. New findings can come from the views, routes, and migrations. To leave those files out, set `Sigfactory.check_templates = false` or `Sigfactory.check_db = false` in `config/sigfactory.rb`.
8. **Let CI boot the app.** `sigfactory check --frozen` now reads the app to compare the committed signatures with it, so the job needs what a boot of your app needs. Run it with the `RAILS_ENV` in which you run `sigfactory rbs`.

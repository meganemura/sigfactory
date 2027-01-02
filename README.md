<p align="center">
  <img src="./docs/sigfactory.svg" alt="sigfactory" width="256">
</p>

# sigfactory

**Verified RBS Generation for Ruby and Rails**

Generate RBS from a running Rails app and use Steep to catch mistakes in queries and method calls. For selected library contracts, Lean 4 proofs connect the rules for choosing types, withdrawing unsupported ones and checking the signatures that sigfactory emits.

[What the proofs cover](docs/verified-rbs-generation.md) explains the assumptions and the checks we run during development. You can use sigfactory without installing Lean. The proofs cover specific generation rules and leave reflection, RBS parsing and other generation paths outside their scope.

[![Verified share of all generated shop methods](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-verified.json)](https://meganemura.github.io/sigfactory/#verified)
[![Methods with a type](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-typed-methods.json)](https://meganemura.github.io/sigfactory/)
[![False findings](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-false-lines.json)](https://meganemura.github.io/sigfactory/)
[![Lean theorems](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-theorems.json)](https://meganemura.github.io/sigfactory/)

The verification badge counts directly checked signatures among all generated methods in the shop fixture. The other badges and [the dashboard](https://meganemura.github.io/sigfactory/) come from the scheduled runs on the [target applications](docs/goals.md#target-applications), each at a pinned commit; the badges show CodeTriage, the first of them. [docs/metrics.md](docs/metrics.md) defines each number.

sigfactory reads the models of a booted Rails app and generates RBS signatures (and JSON facts) for their columns and associations. Can you read the total of a customer’s last order? If that order can be absent, `sigfactory check` flags the call on a possible `nil` before the code runs. Where the app gives its ids [types of their own](docs/rules/README.md#custom-types), Steep also refuses the id of another table. `sigfactory check` runs Steep and rewrites each of those refusals in the model's own words.

It also writes a skeleton of every other class and module the app defines—exact in shape and `untyped` in everything else—so the first check of an app with no signatures of its own reports calls that cannot work, not undeclared classes.

## Documentation

- [Learn sigfactory in chats](https://meganemura.github.io/sigfactory/learn/) — short conversations that start from zero with RBS and Lean, and end with how far sigfactory is today
- [sigfactory for people who use RBS](https://meganemura.github.io/sigfactory/learn/for-rbs-users.html) — how it connects to rbs, Steep, rbs_rails, TypeProf, and other tools, and what it cannot do yet
- [Commands](docs/commands/README.md) — CLI reference (`init`, `rbs`, `check`, `baseline`, `unchecked`, `untyped`, `stats`, `facts`)
- [Add types to a Rails app with a coding agent](docs/typing-a-rails-app.md)
- [Generated signatures and Rails features](docs/signatures/README.md) — skeletons, Rails features, tests, and block self types
- [Diagnose calls and fix application RBS](docs/diagnostics/README.md) — rewritten query errors and false signature checks
- [Type rules and limitations](docs/rules/README.md) — read/write types, custom types, and what stays untyped
- [Terms](docs/terms/README.md) — the words these documents use, in English and Japanese

## Requirements

Ruby 4.0 or later, and Steep 2.2. sigfactory is developed on Ruby 4.1 and tested on 4.1 and 4.0, with Rails 8.1.4.1 and SQLite.

The gem still installs on Ruby 3.4, but nothing tests it there, so it may stop working in any release.

sigfactory boots the app with `bin/rails runner` to read its models (`init`, `facts`, and `rbs`, and `check` when the facts are missing or out of date), and reads the tables from `db/schema.rb` or `db/structure.sql`, so with SQLite or PostgreSQL on Rails 8.1 or later the database can stay down. It asks the database only for a table that the file does not settle, such as a view or a column of a type that Active Record does not know. An app that uses another adapter, changes the adapter in a way that may change a column's type, or runs an older Rails needs a database that accepts connections.

## Quick start

Add sigfactory to the app's Gemfile:

```ruby
group :development do
  gem "sigfactory", require: false
end
```

Install the bundle and run `init` to take the app from nothing to its first check in one command:

```sh
bundle install
bundle exec sigfactory init
```

The first command in an app starts nothing: starting an app runs its code on your computer, so sigfactory [asks you once for each folder](docs/commands/README.md#sigfactory-allow-and-sigfactory-disallow) whether it may. A coding agent has no terminal to answer in, so run `bundle exec sigfactory allow` for it once you trust the app.

sigfactory needs no RBS collection: it generates signatures for Rails and other gems from the booted app, exact in shape and `untyped` where it has no type of its own. If your app already has an `rbs_collection.yaml`, sigfactory builds on top of it and writes only what it leaves out.

`init` ends with the files to commit: `Steepfile`, `config/sigfactory.rb`, `.sigfactory/`, and `sig/sigfactory/`. In `.sigfactory/`, only the baseline is for git: the facts it reads from the app (`.sigfactory/facts.json` and `.sigfactory/facts/`) can take tens of megabytes, sigfactory makes them again when they are missing, and the `.sigfactory/.gitignore` it writes leaves them out. The signatures in `sig/sigfactory/` are for git, so an editor, a coding agent, and plain Steep read the types with no boot, and a diff shows how a type changed.

In CI, run `SIGFACTORY_ALLOW_BOOT=1 RAILS_ENV=development bundle exec sigfactory check --frozen`. It boots the app to read the facts, as the app's tests do, and changes no signature. Boot it in the environment where you run `sigfactory rbs`, which is `development` unless you set another: with `RAILS_ENV=test` an app has other routes and gems, and so other signatures. It exits 2 when the committed signatures are not the ones the app gives now, so a change that needs new signatures fails until someone runs `sigfactory rbs` and commits what it writes. An app that committed its facts with an older sigfactory [takes them out of git once](docs/commands/README.md#facts-in-git).

To set up by hand instead, add a `Steepfile` that reads `sig`, then run `sigfactory rbs` and `sigfactory check`:

```ruby
# Steepfile
target :app do
  signature "sig"
  check "app"
end
```

```sh
bundle exec sigfactory rbs
bundle exec sigfactory check
```

In the Shop app, a customer can exist without any orders. Can we read the total of their last order? Here is `app/services/receipt.rb`.

```ruby
class Receipt
  def amount
    customer = Customer.first!
    customer.last_order.total
  end
end
```

The generated signature is `%a{pure} def last_order: () -> ::Order?`. The `?` allows `nil`. Here is the finding for this line from `bundle exec sigfactory check`.

```
Needs review (1): findings of these kinds can be wrong.
app/services/receipt.rb:4:24: [error] Type `(::Order | nil)` does not have method `total`
```

It stands under [Needs review](docs/commands/README.md#likely-and-needs-review) because every customer in your data may have an order, which no code shows.

If a missing order should give you no amount, write `customer.last_order&.total`. This clears the finding. Calls on `untyped` values go unchecked. [The last line](docs/commands/README.md#what-the-last-line-says) tells you how much type information is available.

Run `sigfactory stats` to see value, type, call, and verification coverage for the checked files (`--json` prints machine-readable output for CI):

```
$ bundle exec sigfactory stats
Value coverage: 52.38% (22/42 places)
  calls: 12 typed, 1 partial, 9 untyped
  reads of locals: 5 typed, 1 interface, 5 untyped
  parameters: 5 typed, 1 interface, 3 untyped
  with the names of classes: 60.00% (30/50 places); without any constant: 52.38% (22/42 places)
  not in the share, names of classes: 8 typed
  not in the share, literals: 11 typed
Types: 12 class or value, 1 interface, 2 void, 6 untyped (21 declared places)
  results: 3 class or value, 0 interface, 2 void, 5 untyped
  parameters: 5 class or value, 1 interface, 0 void, 1 untyped
  instance variables: 4 class or value, 0 interface, 0 void, 0 untyped
Type coverage: 50.00% (5/10 methods)
  scope: 3 checked files (methods with a non-untyped return type count as typed; untyped skeletons and signatures with an untyped return type stay untyped)
Call coverage: 80.00% (80/100 calls)
  breakdown: 80 typed, 15 untyped, 5 error across 3 files
Verified coverage: N/A (no verification evidence at .sigfactory/verified-methods.json)
  scope: all checked files
```

The example app is in `test/fixture/shop`.

### Choosing what to check

In a Rails app `check_templates` starts on, and so does `check_db` where sigfactory can type the migrations. The other three start off.
Set one at a time in `config/sigfactory.rb`, for example `Sigfactory.check_tests = true`.
To get types for more calls in files you already check, start with `infer_types`.
To find problems in more files, choose the rows for those files.

| Switch | What changes | Extra seconds | Errors | Warnings |
| --- | --- | ---: | ---: | ---: |
| All off | Check the files in the Steepfile | 0 | 1 | 2 |
| `infer_types` | Use method bodies, assignments and calls to infer results, instance variables and parameters in the generated RBS | 8.71 | 1 | 2 |
| `check_templates` | Check compiled views and routes and report problems on the original lines | 5.31 | 1 | 3 |
| `check_tests` | Check calls in `test/` and `spec/` without running the tests | 4.90 | 1 | 2 |
| `check_db` | Check migrations and schema files in `db/`, including column calls | 10.89 | 1 | 2 |
| `check_scripts` | Check other Ruby files, including initializers, Rake tasks and scripts | 11.46 | 5 | 4 |

We ran `sigfactory check --no-baseline --json` on the example shop with Ruby 4.0 and scarp 0.2.0.
No real app names or data appear in this comparison.
With all five off, the check took 3.15 seconds.
We timed the first check on three fresh copies per setting and compared the medians.
The extra time includes refreshing the saved facts after a configuration change.
The counts include all diagnostics.
Some can come from missing types, such as the report that `resources` is unknown in the shop's routes.

sigfactory reads the app's views and routes, each compiled to Ruby, and reports on the lines of the original files.
To leave them out, set `Sigfactory.check_templates = false`.

With `infer_types` on, a parameter of an app's method gets the type of what its calls pass, where sigfactory can find every call.
Where a gem may call a method of the same name, or a call passes a value with no known type, sigfactory writes what the method needs from the parameter instead.
A parameter whose body always calls `name` gets an RBS interface with `name`:

```rbs
def greeting: (::Sigfactory::_Needs_name person) ?{ (?) -> untyped } -> ::String
```

`check` then refuses a call where sigfactory is sure that it fails, such as one that passes an `Order`, which has no `name`.
If the body calls `name` only when another argument is true, sigfactory writes an overload for each value of that argument.
Where a call may pass `nil`, the parameter takes `nil` too, and that call is not refused.
Where a call passes something else that sigfactory is not sure about, such as a plain string, the parameter stays `untyped` and no call is refused.
The interface does not say which class the value is, so `sigfactory stats` counts the calls on it on a line of their own, `interface only`, and not as typed.
See [Parameters with an interface of what the body asks](docs/signatures/README.md#parameters-with-an-interface-of-what-the-body-asks).

To check the app's tests too without changing the Steepfile, add `Sigfactory.check_tests = true` to `config/sigfactory.rb`.
The checker then reads `test/` and `spec/` in the target that checks `app/`, from the Steepfile's text, and the file on disk stays as it is.
Where no target or several check `app/`, or the Steepfile's text does not show the target's block under its name, no target reads them, and `sigfactory untyped` says why.
Off by default, because a test calls helpers that sigfactory does not type yet.
A gem that a test helper requires can mix its methods into classes that were there before it, as Mocha mixes `stubs` and `expects` into every object.
That is true in the test process only, so sigfactory writes it under `sig/sigfactory/_tests/`, and the tests are then checked in a target of their own, a copy of the one that checks `app/` that reads that folder too.
The target that checks `app/` never reads it.
A Steepfile that `sigfactory init` writes ignores that folder, so a plain `steep check` of `app/` does not read it either.

sigfactory reads `db/`, the migrations and the schema files, in the same target.
A migration that ran everywhere stays as it is, and it may call code that is gone. To list only what is wrong in the newer ones, name the version of the last one you are done with: `Sigfactory.check_migrations_after = 20250101000000`.
`sigfactory check` then lists the findings in the migrations after that version, and says how many it left out in the ones up to it. Run `sigfactory baseline` after you add or change the line.
`sigfactory init` writes the line with the newest version the app has, so the check starts with the migrations you generate from then on.
To leave all of `db/` out, set `Sigfactory.check_db = false`.
A migration that reads a column a later migration removes is right when it runs, so such a use is not reported.
A migration calls the schema statements through `method_missing`, which sends them to the connection.
Where every database configuration names one adapter and the migration strategy is Active Record's own, sigfactory declares the adapter's methods on the migration, types the block of `create_table` and `change_table` with what the adapter makes, and types the self of `ActiveRecord::Schema[8.1].define`, so `t.strng` and `add_colum` are check lines.
Elsewhere the statements are not declared, and each one would be a check line, so `check_db` starts off there: in an app with several adapters, in an app whose RBS collection declares `ActiveRecord::Migration`, and in a project with no Rails app.

`Sigfactory.check_scripts = true` does the same for the other Ruby files of the app, in the same target.

With `infer_types` on, sigfactory types `params[:key]` in the routes of a [Grape](https://github.com/ruby-grape/grape) API from the `params do` block above them: `requires :id, type: Integer` makes `params[:id]` an `Integer`, or nil where a request may leave it blank.
A key stays untyped where sigfactory sees that code may write it after Grape's check, and `sigfactory untyped` says why.

With `infer_types` on, `check` also holds the object in `present order, with: OrderEntity` to the entity: each name the entity exposes must be a method of the object, and a type written in `documentation: { type: Integer }` must agree with what the method gives.
The check says `OrderEntity` exposes `nmae`, but `Order` has no such method.

With `infer_types` on, sigfactory types the attributes of a class with no table, such as a form object, from what it declares with `ActiveModel::Attributes`: `attribute :quantity, :integer` makes `quantity` an `Integer` or nil, and the check refuses `form.quantity = Date.today`, which the cast cannot read.
It types integers, floats, decimals, booleans, and strings. A date or a time stays untyped, since its cast hands back a value it does not know.
An attribute also stays untyped where code run after the boot may declare it again or write its value without the cast, and `sigfactory untyped` names the line.
The types take one thing for granted, which `sigfactory assumed` prints: a value that reaches the form converts as Ruby's own classes do.

With `infer_types` on, sigfactory types what a [GraphQL](https://graphql-ruby.org/) mutation or resolver gets, from the arguments it declares: `argument :count, Integer` makes the `count:` of `resolve` an `Integer`, and an input object's readers get their types the same way.
It types integers, floats, strings, booleans, dates, times, enums, and input objects. An enum's type is its values, such as `("paid" | "pending")`. A list stays untyped, since a query can put a nil in it, and so does an `ID`, a text that code hands to integer keys.
A required argument has a type only where the schema sets `allow_legacy_invalid_variable_usages(false)`: without it, graphql-ruby accepts some queries that bring a nil there, with only a warning in the log.
An argument with `prepare` or `loads`, and one that other code may give a value to, stays untyped, and `sigfactory untyped` gives the reason.
The types stand on the code of graphql-ruby 2.6.16 and 2.6.17. An app on another version gets none until its code is read.

With `check_scripts` on, the checker uses the application as self in `Rails.application.configure` when the booted application inherits the reviewed method.
An initializer keeps the receiver its own code gives it.

importmap-rails, Puma, and SitemapGenerator run `config/importmap.rb`, `config/puma.rb`, and `config/sitemap.rb` on objects of their own.
sigfactory asks each library which object that is, without running a line of your file, so `pin`, `threads`, and `add` are calls on it, and a misspelled one is a check line.
Where the library gives no one class, the checker reads the file's top level as `Object`, and `sigfactory untyped` says why.

A Rake file is read as Rake runs it, on Ruby's main object with Rake's DSL, so `task` and `namespace` are calls on self there.
These include `config/`, `lib/`, Rake tasks, the `Rakefile`, `config.ru`, and the scripts in `bin/` and `script/` that start with a Ruby shebang.
This starts off because these files call Rails and Rake through methods that sigfactory does not type yet.

When a helper requires `rspec/rails`, a group with a literal `type:` gets the matching request, controller, helper, routing or feature module where the checked configuration holds.
A direct call to `config.infer_spec_type_from_file_location!` in the helper lets the folder supply a missing type.
A group has the modules of the files its own file loads: through a literal `require` at the top, through a literal pattern such as `Dir[Rails.root.join("spec/support/**/*.rb")].each { |file| require file }`, or through `--require` in `.rspec`.
A computed type stays unknown.
`sigfactory untyped` explains why a group has no module.

### A gem with no Rails app

In a folder with exactly one `*.gemspec` and no `bin/rails`, `init`, `rbs`, `check`, and `untyped` read the project from its text and run none of its code. The Steepfile is read as Steep reads it. sigfactory writes an `untyped` skeleton of each class and module the checked files define: its methods, its constants, and, for a `Struct.new` or `Data.define` class with literal members, its readers and `new`. With `Sigfactory.infer_types = true` in `config/sigfactory.rb`, it also types method results and instance variables from the code; `init` writes that line commented out. `sigfactory untyped` lists what the text does not settle, such as a `define_method`, a `def` in a block, or a `method_missing`. `config/sigfactory.rb` is read for its switches as written, and each takes `true` or `false`.

## Commands

Run each command from the app's root. See [Commands](docs/commands/README.md) for all flags, exit codes, and details.

| Command | Description |
| --- | --- |
| `sigfactory init` | Set up `Steepfile`, `config/sigfactory.rb`, facts, RBS, and `.sigfactory/baseline.json` in one step |
| `sigfactory allow` | Allow sigfactory to start the app in this folder, once. `sigfactory disallow` takes it back |
| `sigfactory rbs` | Write `sig/sigfactory/` from facts and the app's own signature files (boots the app only when inputs changed). Keep your own files outside that folder: sigfactory stops when it finds one there, and never removes it |
| `sigfactory check [PATH ...]` | Update facts and RBS, then type check with Steep (`--json`, `--frozen`, `--no-baseline`) |
| `sigfactory baseline` | Record existing unrewritten diagnostics and untyped calls in `.sigfactory/baseline.json` |
| `sigfactory unchecked [PATH ...]` | List query calls sigfactory could not check because the receiver is `untyped`, with candidate models |
| `sigfactory untyped` | List what sigfactory leaves `untyped`, why, and how to fix it. The classes of gems that no signature declares are counted by gem; `--all` lists each |
| `sigfactory untyped --roots` | Rank first causes by the number of calls with an untyped receiver. Each call counts once, at the first loss of type in its receiver chain. One line of code can hold back every instance variable of an app; the calls on those variables count at that line. Where the line is a load of YAML that may build any class, as `YAML.load_stream`, the fix names the load to write instead, which holds nothing back. This does not predict how many calls a signature would fix. Use `--json` for one object per row. |
| `sigfactory untyped --lines [--passed REPORT]` | List the methods where one line of RBS would settle calls. The ones where you only have to say yes come first, then the ones with a few types to choose from, and in each group the line that would settle the most calls: the calls with an untyped receiver that lead back to the method's parameters, the line to start from with the types its own calls pass, whether making the method private would do, and up to three classes that have every method the code calls on a parameter, as a question. `--passed` takes what `sigtap report DIR --json` prints after `sigtap run --untyped --dir DIR -- COMMAND` ran your tests, and puts what they passed beside each question: the classes, how many calls, and the test line of the first. A suggested class is a guess and is never written as a type: a test shows some of the values a method takes. Each count is the most a line can settle. Use `--json` for one object per row. |
| `sigfactory assumed [PATH ...]` | List what `check` let pass on something it took for granted, such as that a method of a model runs on a saved record, the calls in tests on a value that may be nil, which the test itself shows when it runs, each type written by hand under `sig/` that a value with no type reaches, with how many places agree with it, and what each shipped type takes for granted. Where one of those does not hold in the app, copy its sentence into `config/sigfactory.rb` as `Sigfactory.does_not_hold "..."`, and the types that stand on it stay untyped |
| `sigfactory assumed --leaks [SIGNATURE ...]` | List, for each type written by hand under `sig/`, every place that could still make it wrong though all the other written types hold: a value with no type, with the call it comes from, what may be put into a list or a hash later (`fill`), or a reason why sigfactory's own rules would not give the type. What sigfactory cannot follow is a row too (`unread`). A type with no row stands on the other written types and on what `sigfactory assumed` lists. Without `--json` it prints one line for each place, the place that most written types depend on first, with an example and the line numbers in the `--json` output for the same arguments. It reports progress on standard error. `sig/sigfactory/` changes while it runs and is put back at the end. With a signature file, it judges only the types of that file, after the same inference rounds; `--preview` is the one that skips them. It needs `Sigfactory.infer_types = true` |
| `sigfactory assumed --roots [--json]` | [Review shared assumptions](docs/premise-roots.md) in order of the number of distinct types they support. |
| `sigfactory templates DIR` | Write the app's templates as Ruby, each line at its template line, and the Ruby files the checker reads with notes, with the calls the checker found in them, for a rename tool to read (`templates.json`, the compiled files, `noted/`, `calls.json`) |
| Router calls in `DIR` | On Rails 8 and later, `routes` in `templates.json` lists the compiled files. Each action call stays on the line where Rails drew its route. `unsettled_routes` lists destinations left out and why. Each view lists its possible actions in `default_render`. Turn on `check_templates` to check the calls too. |
| `sigfactory checked [--frozen] DIR` | The same texts (with `--frozen`, hold the committed signatures to the app as `check --frozen` does), with the templates only where `check_templates` is on: what `check` reads in place of the files. Its Steepfile is the effective one with every Ruby file of the app checked (the tests, `db/`, `config/`, Rake tasks, and scripts), so a rename tool sees every call |
| `sigfactory facts [--json]` | Boot the app, read its models, and write `.sigfactory/facts.json` and `.sigfactory/facts/` |

## Checking with scarp

[scarp](https://rubygems.org/gems/scarp) is a type checker written in Rust that reports what Steep 2.2 reports. When the `scarp` gem is in the bundle and has a binary for the platform (Apple silicon macOS or glibc Linux), `sigfactory check`, `baseline`, `unchecked`, and `init` use it automatically. A check of the example app took 8.3 s with Steep and 1.2 s with scarp.

```ruby
group :development do
  gem "sigfactory", require: false
  gem "scarp", require: false
end
```

On any other platform, or without the gem, sigfactory uses Steep. `SIGFACTORY_CHECKER=steep` forces Steep, and `SIGFACTORY_CHECKER=scarp` stops if scarp cannot run. Where the two differ, Steep is authoritative.

The `scarp` gem pins one `rbs` version (4.3.0 today), so adding it to the Gemfile can change the app's `rbs` version in `Gemfile.lock`. When `rbs` changes, the next command refreshes `.sigfactory/facts.json` automatically (or run `sigfactory facts`). If `Steepfile` names a standard library that the pinned `rbs` ships no signatures for, sigfactory leaves it out and prints a note; plain Steep stops there, so to run it, remove only those names from the `library` line and keep the others. sigfactory finds scarp only through `require "scarp"` in the bundle, not a `scarp` binary installed outside it, so an app that must stay on another `rbs` version (such as 4.4.1) omits the `scarp` gem and checks with Steep.

## How it works

`sigfactory facts` runs `lib/sigfactory/reflect.rb` inside the app via `bin/rails runner`, using the app's own bundle. Everything else reads the JSON it writes and never boots the app:

- `lib/sigfactory/declarations.rb` reads the app's own signature files and library signatures.
- `lib/sigfactory/outline.rb` reads non-autoloaded checked code (such as tests) from source with Prism.
- `lib/sigfactory/signatures.rb` generates RBS from facts, declarations, and outlines.
- `lib/sigfactory/false_signatures.rb` compares what the app's signature files claim against what the booted app reports.
- `lib/sigfactory/undefined_claims.rb` finds, in a gem, the methods its signature files claim and nothing in it defines.
- `lib/sigfactory/project.rb` and `lib/sigfactory/scarp_project.rb` interface with Steep and scarp.
- `lib/sigfactory/results.rb` turns the types the checker gives the bodies of the app's own methods into their result types, when `config/sigfactory.rb` turns that on (off by default; see [Result types from the method bodies](docs/signatures/README.md#result-types-from-the-method-bodies)).

## Help wanted

sigfactory is tested on a few public apps only. Three kinds of help move it forward, and a coding agent can do each:

- **Try it on your app.** [Give your agent the Rails typing prompt](docs/try-on-your-app.md) to try the skill and review a fictional store report. Nothing is sent without your explicit approval.
- **Add a Lean contract for a Rails feature.** Each feature in [`verification/metrics/features/`](verification/metrics/features) with no model, or with no check on a target, is an open task. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to take one.
- **Let your agent work a queue.** [CONTRIBUTING.md](CONTRIBUTING.md#3-let-your-agent-work-a-queue) has prompts that take an issue of a queue (a contract to write, a typing rule to add, a merged change to attack), do it with the repository's skill, open a pull request, and take the next one.

## License

MIT. See [LICENSE](LICENSE).

---

[Japanese](README.ja.md)

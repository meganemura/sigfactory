# Commands

[sigfactory](../../README.md)

Run each command from the app's root.

## `sigfactory init`

Takes an app from nothing to its first check. Each step does only what is missing, so a second run writes nothing, and it prints one line for each thing it wrote or found already there. In a folder with no `bin/rails` and exactly one `*.gemspec`, it prepares the gem from its text and boots nothing. In any other folder with no `bin/rails` it writes nothing.

1. **Steepfile.** With no `Steepfile`, it writes one with a single target that reads `sig` and checks whichever of `app` and `lib` the app has. An existing `Steepfile` is never modified: if it reads no signature in `sig/sigfactory`, `init` prints the line to add.
2. **RBS collection.** It writes no `rbs_collection.yaml` and installs nothing: it never reaches the network. When the app has a collection of its own that is not installed, it prints `bundle exec rbs collection install` and continues.
3. **Custom attribute types.** With no `config/sigfactory.rb`, it writes one with a commented-out `Sigfactory.attribute_type` line for each attribute type sigfactory does not know, so the app can fill in two classes and uncomment it.
4. **Facts and signatures.** It writes the facts and signatures, as `sigfactory rbs` does.
   - When `init` wrote the `Steepfile` in step 1, it adds the standard libraries the app needs (such as `library "net-http"`) and prints the line. With an RBS collection, it adds each library that RBS ships signatures for, that the collection leaves out, and that the app leans on a class of (such as `Net::HTTP`). With no collection, it adds each library the booted app can call, so plain Steep reads what sigfactory reads (see [`sigfactory rbs`](#sigfactory-rbs)).
   - An existing `Steepfile` is not modified: for a target with no collection, `init` prints the `library` line that plain Steep needs, and a later run prints it again when the app comes to call another library.
5. **Baseline.** With no `.sigfactory/baseline.json`, it writes one, as `sigfactory baseline` does, and prints the diagnostics sigfactory rewrote and the count. When one already exists, it prints what `sigfactory check` would. When the app has a collection that is not installed, or the `Steepfile` reads no signature in `sig/sigfactory`, it writes no baseline and says why.

It ends with the files to commit and the two commands that matter from there. It exits 1 when it could not write the baseline, and 0 otherwise.

## `sigfactory facts [--json]`

Boots the app, reads its models, and writes `.sigfactory/facts.json`. With `--json` it also prints the facts to stdout. When the app does not boot, it prints the app's own error and one line explaining the failure, and exits 1.

### Facts in git

The facts are a cache: sigfactory makes them again when they are missing or out of date. The first run in an app writes `.sigfactory/.gitignore`, which leaves out the facts, `.sigfactory/results.json` (the types from the method bodies), and `.sigfactory/cache/`. They change with most changes of the code, so in git two branches would often conflict there.

An app that committed its facts with an older sigfactory takes them out of git once:

```sh
git rm -r --ignore-unmatch .sigfactory/facts.json .sigfactory/facts .sigfactory/results.json .sigfactory/.gitattributes
bundle exec sigfactory rbs
git add .sigfactory/.gitignore
```

## `sigfactory rbs`

Writes `sig/sigfactory/` from the facts and the app's own signature files.

### When it boots the app

It reads the app again only when a file the facts depend on changed since they were written: `db/schema.rb` or `db/structure.sql`, a Ruby file the app's autoloaders load, `config/sigfactory.rb`, `config/application.rb`, or `Gemfile.lock`.

A change to one of the app's own signature files, the `Steepfile`, or `rbs_collection.lock.yaml` changes what sigfactory writes without booting the app, unless a signature file now names a class, method, or constant the facts were not asked about: only the booted app can say whether it has one. A change to a file the `Steepfile` checks that the autoloaders do not load (such as a test) also needs no boot, because sigfactory reads it from source on every run.

### Output and ownership

sigfactory owns `sig/sigfactory/`: it removes any file that no class produces any more, and a second run writes nothing. When one of the app's signature files does not parse, it prints the file and the parser's message, exits 1, and writes nothing.

### Result types from the method bodies

Where `config/sigfactory.rb` turns them on (`Sigfactory.infer_types = true`), `sigfactory rbs` writes the signatures, type checks the checked files, writes the types the checker gave the bodies of the app's own methods and the values written to their instance variables, and the types of the values every call passes to a method of an app, or to a private method or `new` of a gem, and checks again, until a round changes nothing or, after 12 rounds, one does more than add types. It prints one line with the count of methods, variables, and parameters it typed and the rounds it ran. It keeps the types in `.sigfactory/results.json`, so a run with nothing changed runs no round. See [Result types from the method bodies](../signatures/README.md#result-types-from-the-method-bodies). It then gives the parameters that are left [an interface of what their bodies ask](../signatures/README.md#parameters-with-an-interface-of-what-the-body-asks), which takes a few more checks of the same files, and prints how many got one, how many got [the class that Active Record takes](../signatures/README.md#the-class-that-active-record-takes), how many got [the type of the place they are handed on to](../signatures/README.md#the-type-of-the-place-it-is-handed-on-to) and how many others take any value. A parameter that a method keeps in an instance variable is [read on through the variable](../signatures/README.md#a-value-that-an-instance-variable-keeps).

### Library signatures and caching

### `sigfactory rbs --since REF`

Writes the signatures, and then prints the ones that a change since `REF` touches, before and after, for whoever has to know what a patch does without reading `sig/sigfactory/`: a coding agent before it hands its work on, or a person who opens the pull request.

````
```diff
# app/models/account.rb
 class Account
-  def owner: () -> User
+  def owner: () -> (User | nil)
+  def note: (Hash[String, untyped] row) -> untyped
     # returns from `row["note"]` (app/models/account.rb:12)
 end
```

`Account#owner` may now give `nil`, and these calls outside the change take it:
- app/views/accounts/_header.html.erb:3 `<%= account.owner.name %>`
````

- A method is in the list where its code differs, comments and layout left out, or where its signature does. The ones whose signature alone differs stand apart, since the patch does not show them.
- A type that names no class has a line below it that says where the value comes from: the expression, with its file and line. `not known` stands in front of the reason where no one place gives it. Where neither is sure, there is no line.
- The calls at the end are the ones that no line of the change touches and that may now be given a value they were not given before. `sigfactory check` says which of them break.

The change is what the files on disk hold, committed or not, since the commit where the branch left `REF`, as for [`untyped --since`](#sigfactory-untyped---since-ref). It reads the `sig/sigfactory/` committed there. Tests and `db/` are left out.

`sigfactory rbs` reads the library signatures the `Steepfile` names, so it requires a `Steepfile`.

In a target that reads no RBS collection, it also reads the signatures RBS ships for each standard library the booted app can call, even when the `Steepfile` does not name it: a library with a file the app has loaded (such as `json` or `tmpdir`), and one that is a gem of the app's bundle (such as `bigdecimal`). The `Steepfile` on disk stays as it is, and `sigfactory check` reads the same libraries. The app is asked with those libraries declared, so the first read of an app with no collection boots it twice. A collection's lock names the standard libraries itself.

sigfactory caches what library signatures declare in `.sigfactory/cache/`, keyed by the path and content of each library signature file it reads, so it parses them again only when one changes (such as after a change to `rbs_collection.lock.yaml`). That folder has its own `.gitignore`, because the key names files by their place on one machine. With scarp, `sigfactory check` also keeps there what Steep said of the calls it asks Steep about, and asks again only when a signature, the `Steepfile`, a gem's version, or the code around such a call changes.

## `sigfactory check [--json] [--frozen] [--no-baseline] [PATH ...]`

Brings the facts and signatures up to date, then type checks the app with its `Steepfile`, in process. It prints each error and warning as `path:line:column: [severity] message`, then the count on stderr. It exits 0 when it printed none and 1 otherwise. Passing one or more `PATH` arguments limits the check to those files.

### Baseline handling

When `.sigfactory/baseline.json` exists, `check` hides the diagnostics in the baseline and prints how many were hidden: `3 diagnostics (84 in the baseline)`.

- A diagnostic sigfactory rewrote is always printed, but for a read before the record is saved (kind `unsaved_read`), which the baseline holds.
- When a file has more occurrences of a diagnostic than the baseline holds, the last ones in the file are printed.
- When the baseline holds a diagnostic that no longer occurs, or occurs fewer times, `check` prints how many and `run sigfactory baseline` on stderr, and does not fail.
- With a `PATH` argument, it judges the baseline for those files only: a run that did not check a file cannot know whether its entries still occur.

### Additional checks

- **Untyped calls (`Sigfactory::UntypedCall`).** With a baseline, each call whose receiver Steep types as `untyped` is reported as a warning: ``path:line:column: [warning] Steep cannot check the call to `METHOD`: its receiver is untyped``. Steep checks neither the method nor the arguments of such a call. The baseline records how many of these each file has per method, so new code cannot add one unnoticed, and a call that becomes typed makes the baseline stale. These are all the calls Steep cannot check (as `steep stats` counts them); `sigfactory unchecked` lists only the query calls among them, and why.
- **Unchecked code (`Sigfactory::NotChecked`, kind `not_checked`).** Code that Steep did not check is always reported as an error, regardless of `Steepfile` settings, and never goes into the baseline. Steep reports this as a hint or not at all, so a run could otherwise look clean where nothing was checked: a file that does not parse, a file Steep stopped on (one wrong `@type` annotation is enough), and a node Steep raised an error on.
- **False application signatures (`Sigfactory::FalseSignature`).** Claims in the app's own signature files that the booted app denies are reported as errors at the place the signature writes them. See [Where the app's own signatures are wrong](../diagnostics/README.md#where-the-apps-own-signatures-are-wrong). They have no kind, so the baseline holds them like any other unrewritten diagnostic, and fixing a signature makes the baseline stale. Passing a signature file path selects its findings.

### What check takes for granted

A method of a model that Rails does not run before the row is written is checked as code of a saved record (see [Saved records](../rules/README.md#saved-records)). Nothing shows that the app never calls it on a record from `new`. So after the count, `check` says on stderr how many reads passed on that: `sigfactory: took 36 reads as reads of a saved record; sigfactory assumed lists them`.

- The line does not change the exit code, and the baseline does not hold these reads.
- It takes one more type check, with every such method read as code that runs before the write.
- With `--json` there is no line and no second check.

### Flags

- `--no-baseline` prints every diagnostic and leaves out untyped calls (an app typically starts with hundreds).
- `--json` prints one JSON object per diagnostic it would print as text: `path`, `line`, `column`, `severity`, `id`, and `message`. Rewritten diagnostics also include `model`, `kind` (`missing_column`, `missing_association`, `wrong_type`, `unsaved_read`, or `needs`, which has no `model`), `name`, and `suggestion`. Code Steep did not check has `kind` `"not_checked"`.
- `--frozen` is for CI. It holds the committed `sig/sigfactory/` to what `sigfactory rbs` would write, and changes no signature file. It exits 2 with the first file that differs, the Ruby, and the `RAILS_ENV` it ran in: `sigfactory: sig/sigfactory/order.rbs is not what sigfactory rbs writes here (Ruby 4.0, RAILS_ENV development); run sigfactory rbs and commit sig/sigfactory/`. It also exits 2 when the baseline holds a diagnostic that no longer occurs, so a baseline only shrinks. It reads the app again when the facts are missing or out of date, so CI needs what a boot of the app needs. Boot it in CI on the same minor version of Ruby and with the same `RAILS_ENV` as where you run `sigfactory rbs`: with `RAILS_ENV=test` an app has other routes and gems, and so other signatures. Commit `sig/sigfactory/` and `.sigfactory/baseline.json`.

## `sigfactory baseline`

Runs the check and writes `.sigfactory/baseline.json`: each diagnostic sigfactory did not rewrite, each read before the record is saved, and each untyped call, recorded by path, id, message, and count—with no line number, so editing above a diagnostic does not knock it off the baseline.

It prints the diagnostics it leaves out (the other rewritten ones) and the count, as the next check will. A second run with nothing changed writes nothing. A baseline written by an older sigfactory (format 1, without untyped calls) cannot be read: run `sigfactory baseline` again. When the `Steepfile` reads no signature in `sig/sigfactory`, it writes nothing and exits 2.

## `sigfactory unchecked [--json] [PATH ...]`

Lists the query calls sigfactory could not check, and why, as far as that can be said for sure.

It inspects each call to a query method that only Active Record answers (`where`, `find_by`, `pluck`, `order`, `includes`, and the others `lib/sigfactory/registry.rb` does not mark as common Ruby names) with at least one argument, in the files the `Steepfile` checks.

- A call is checked when Steep types its receiver as a model, its relation, or its association proxy.
- When Steep types the receiver as `untyped`, the call is listed as `path:line:column: METHOD is not checked: RECEIVER is untyped`, followed by what the receiver is when syntax and Steep determine it: an instance variable whose class declares no type for it, a parameter of a method with no signature or only sigfactory's skeleton, a local variable, or what a method returns.
- A call on a receiver of any other type is not a query on a model and is not listed.
- A chain of calls on an untyped receiver is followed back to where it starts.

On stderr it prints how many calls are checked, such as `checked 10 of 12 query calls`, and exits 0. `--json` prints one object per call with `path`, `line`, `column`, `method`, `receiver`, `kind`, `name`, and `owner`, plus `calls` and `models` (described below) when present.

### Candidate models

When the chain starts at a parameter, local variable, or instance variable, `unchecked` also reports which models answer every method the code calls on that variable directly: within its method for a parameter or local variable, and within the instance methods of its class in the same file for an instance variable (including `test`, `setup`, and `teardown` blocks in tests).

A model answers what its facts give it: its attributes, aliases, associations (with Rails-generated methods), enum `x?`/`x!` methods, accessors, and the public instance methods defined by it, its superclasses, and included modules or generated by Rails. In the example app:

```
test/support/receipt_printer.rb:6:64: where is not checked: customer.orders is untyped; customer is a parameter of ReceiptPrinter#heading, and sigfactory's skeleton leaves it untyped; Customer is the only model that answers email and orders
test/support/receipt_printer.rb:8:38: where is not checked: order.line_items is untyped; order is a parameter of ReceiptPrinter#lines, and sigfactory's skeleton leaves it untyped; LineItem and Order answer line_items and total
```

`LineItem` answers `total` because it delegates unknown methods to its order via `delegate_missing_to`. Nothing extra is added when no model or more than three models match, when the variable is assigned more than once (such as a reassigned parameter), or when the code calls a query on it that a record does not answer (such as `order`, indicating a class or relation). Methods Active Record gives every model (such as `save`) are not in any model's facts, so calling one leaves nothing to say. A model that forwards unknown methods to an unnamed object (via `delegate_missing_to` to a polymorphic association or its own `method_missing`) answers only what its facts give it.

This is a statement about the models, not an inferred type: the value could be anything else that responds to the same names, and sigfactory writes no signature from it. To have the call checked, declare the type in the app's own signature files, such as `def heading: (Customer customer) -> String` under `sig/`. `--json` outputs these as `calls` and `models`.

## `sigfactory untyped [--all | --since REF] [--json]`

Lists what sigfactory leaves untyped, why, and what the app can do about it, grouped by class or module. A reason that holds more than three entries is printed once, at the first of them, with three of the entries and how many it holds. `--all` prints each entry on its own line. `--json` prints one object per entry with `owner`, `subject`, `reason`, and `fix`.

A parameter that has [an interface](../signatures/README.md#parameters-with-an-interface-of-what-the-body-asks) and no class is not untyped. These come after the untyped entries of the app, one line each, with the reason no class is known:

```
Greeting parameter person of method heading has an interface alone, ::Sigfactory::_Needs_name, since its class is not known: the value passed at app/models/greeting.rb:10 is untyped
```

`--json` prints them last, as objects with `owner`, `subject`, `interface`, and `reason`.

### `sigfactory untyped --since REF`

Lists the lines a change adds that keep a method, a parameter, or an instance variable without a type, where another way to write the line has one. It exits 1 when there is one, so CI can hold new code to it, and a coding agent can ask before it hands its work on:

```
$ sigfactory untyped --since origin/main
app/services/import.rb:4: `JSON.parse(text)["title"]` is data from outside, and no code says what class it has
  write: say what it is in a comment where you read it, `title = JSON.parse(text)["title"] #: String?`; nothing holds the value to that while the code runs, so where it has to be right, or is a number, convert it: `String(JSON.parse(text)["title"])`, or `Integer(String(...))` or `Float(String(...))` for a number; `String(nil)` is `""`, so ask `.presence` or `.empty?` where it may be missing
  no type for: Import#title
```

It needs `Sigfactory.infer_types = true` in `config/sigfactory.rb`. It works out the types of the whole app, so it takes as long as `sigfactory rbs`: from seconds in a small gem to many minutes in an app. The change is what the files on disk hold, committed or not, since the commit where the branch left `REF`; with `HEAD`, it is what is not committed yet. sigfactory runs nothing of that commit. It reads the `sig/sigfactory/` committed there, so commit what `sigfactory rbs` writes, as `check --frozen` asks too.

Three things are never held against a change:

- a place that had no type before it;
- a cause on a line that the change does not add, or that it only moves;
- a cause that nobody can settle in the app, such as a gem with no types. The command counts these places on standard error, and exits 0.

These are the forms it names. A test runs both sides of each, so what the message says to write has a type:

| On a new line | Write instead |
| --- | --- |
| a value read out of `JSON.parse`, `YAML.safe_load`, `params`, or `session` | a comment behind the read, `q = params[:q] #: String?`, or for a whole document `#: { "name" => String?, "size" => Integer? }`. Where the value has to be right, `String(...)` around the read, or `Integer(String(...))` or `Float(String(...))` for a number |
| such a comment that says `untyped` itself | the names the code reads, with their classes |
| `count = Order.count #: String`, where the code gives another class than the comment says | no comment, or a conversion |
| `options[:limit]` of `**options` or `options = {}` | a keyword, `limit:` |
| a list or a hash that starts empty and is filled in `each` | `map`, or `to_h` with a block |
| `2 * 5.minutes` | `5.minutes * 2` |
| `public_send(name)`, `map(&name)`, `instance_variable_set`, or `class_eval` with a name or code that the text does not write out, `Marshal.load` | the call, the variable, or the method written out; JSON in place of `Marshal` |
| `Import.new(json, **import_options)`, with a hash whose keywords the call does not name | each keyword in the call, `limit: 5` |
| a parameter of a method that no code calls | a call, a test, or no method |

A comment changes nothing of what the code does, so it is the smaller step in code that exists. It is a claim, though: a request may send `q[]=1`, and `params[:q]` is then an Array whatever the comment says. `String(...)` holds the value to its class while the code runs. The types that rest on a comment go on to the callers as any other, and [`sigfactory assumed`](#sigfactory-assumed---json-path-) lists each comment. In a gem the comments are not read, so there the command says to convert.

Two things are said as advice, with no failure. A method that hands on what its caller gave, as `new(self, **)` in `def statistics(**)`, gives the parameters no type, where `limit: limit` does. And where a gem or Ruby calls a method of the same name as a new one, as `build(client)`, sigfactory cannot tell the calls apart, and the parameters stay untyped; a name that nothing else has gives them a type. Both are good Ruby as they are, so the command does not exit 1 for them.

A line that takes the types of other places away is named with them, as one `map(&name)` can do for most of an app. The rows on options, on `**`, and on a method that no code calls, and the advice, are not asked of a gem, whose callers are outside. The last row is asked only where `Sigfactory.check_templates = true`, since a template may be the caller. Where a line has to stay as it is, write the type of its method in a signature file of your own under `sig/`; sigfactory then leaves that method to you.

`--json` prints one object per line of the change, with `path`, `line`, `form`, `what`, `write`, `places`, `lost`, and `fails`, which is false for advice.

## `sigfactory assumed [--json] [PATH ...]`

Lists what `check` let pass on something it took for granted and cannot show. Nothing in the list is an error.

First come the types of library methods that sigfactory ships and the app gets, one line for each thing such a type takes for granted (see [Library methods with a checked type](../signatures/README.md#library-methods-with-a-checked-type)):

```
Rails.application: The application installed at boot stays the instance of the class found in the application file.
Rails.application: library values: no code replaces a value that a library holds in a way that hides the name of what it writes, such as a method name, a variable name, or a string of code that is put together at run time or handed on to the file that writes it, or a class reached without its constant
```

Where such a sentence does not hold in the app, copy it into `config/sigfactory.rb` as `Sigfactory.does_not_hold "..."`, and the types that rest on it stay untyped. The sentence that starts with `library values` is [the premise on values a library holds](../signatures/README.md#the-premise-on-values-a-library-holds), which many types share, so `grep` finds them all.

Next come the types that a comment in the code says, as `q = params[:q] #: String?` or `# @type var q: String?`. The checker takes the author's word for them:

```
app/controllers/orders_controller.rb:12: `String?`: The value is what the comment beside it says; nothing holds it to that while the code runs.
```

Then come reads of a record. A method of a model that Rails does not run before the row is written is checked as code of a saved record, so a `NOT NULL` column reads as non-nil in it (see [Saved records](../rules/README.md#saved-records)). Any method can be called on a record from `new`, though, and `assumed` lists each read that is `nil` then:

```
app/models/story.rb:88:11: Story#score can be nil if gone? runs before the record is saved. nil has no method <.
```

- It type checks the app twice: as `check` does, and with each of those methods read as code that runs before the write. It lists what only the second check reports, in those methods.
- A refused call on a column or an association is in the model's words, as above. Anything else, such as that value handed on as an argument, keeps Steep's words.
- A method is read this way only where `check` could read it so: a `def` in the model's own class body whose body starts on a line of its own. Code in a concern or in a parent class and an endless `def` are not in the list.
- Passing one or more `PATH` arguments limits the list to those files.

On stderr it prints the counts, such as `54 assumptions of the types sigfactory ships`, `3 types taken from a comment`, and `36 reads taken as reads of a saved record`, and exits 0. `--json` prints one object per line: `method` and `assumed` for a type of a library, `path`, `line`, `type`, and `assumed` for a comment, and for a read an object with the fields of a `check` diagnostic; a read in the model's words has the kind `unsaved_read`.

Read the list before code starts to call a model's methods on records that are not saved, or to see how much the check leans on this. To make one of the reads safe, check for `nil` there.

## `sigfactory stats [--json] [--frozen] [--evidence PATH] [PATH ...]`

Reports application type coverage, call coverage, and Verified RBS Generation coverage over the checked files, with counts, denominators, percentages, and scope.

```
$ bundle exec sigfactory stats
Type coverage: 50.00% (5/10 methods)
  scope: 3 checked files (methods with a non-untyped return type count as typed; untyped skeletons and signatures with an untyped return type stay untyped)
Call coverage: 80.00% (80/100 calls)
  breakdown: 80 typed, 15 untyped, 5 error across 3 files
Verified coverage: N/A (no verification evidence at .sigfactory/verified-methods.json)
  scope: all checked files
```

- **Type coverage.** Counts distinct application methods defined in the checked files (`methods_typed / methods`, matching `docs/metrics.md`). A method counts as typed when its RBS signature has at least one overload with a non-`untyped` return type. Untyped skeletons and partial signatures whose return type is `untyped` stay in the denominator as untyped.
- **Call coverage.** Sums `typed`, `untyped`, and `error` calls across all checked files and divides `typed / all`, matching Steep 2.2 `steep stats --format=csv`. File percentages are never averaged. If any checked file could not be typed, the output flags an incomplete run.
- **Verified coverage.** Reads a `verified-methods.json` report (format 1, default `.sigfactory/verified-methods.json`, or `--evidence PATH`) and reports `verified / generated` across all generated methods including skeletons. Evidence must match the current app name and git revision; missing, incomplete, or stale evidence prints `N/A` with a reason (and `null` in `--json`). Verification is never inferred from RBS, and the first two metrics work without Lean.
- **Zero vs. unavailable.** A measured zero prints `0.00%` (`0.0` in `--json`). An empty denominator or unavailable measurement prints `N/A` (`null` in `--json`) with a `reason`.
- **Flags.** `--json` prints a single JSON object for CI. `--frozen` holds the committed signatures to the app and changes none, as `check --frozen` does. Passing `PATH` arguments scopes type and call coverage to those files.

## `sigfactory templates DIR` and `sigfactory checked DIR`

Write into `DIR` the texts the checker reads in place of the app's files, for a tool that renames methods, so it can tell which method a call reaches where the checker does not read the file as it is. A path in `DIR` names a file by its path from the app's root.

- `templates.json`: `{"version": 1, "templates": [...], "forwards": {...}, "noted": [...], "apart": {...}}`. Each template has `path` and `handler`, and `compiled`, the Ruby file its handler made of it (`<path>.rb`), or `reason` when the handler gave no Ruby without a render. `forwards` maps each method a view class declares in place of its owner's, as `helper_method` makes it, to the methods of the owners that answer it.
- One Ruby file per compiled template. Line N is the template's line N. Line 1 opens the view class and the method before the template's own line 1, and one closing line follows the last line.
- `noted` lists each Ruby file of the app that the checker reads with notes: `path`, the file; `text`, the noted text in `DIR` (`noted/<path>`); `original`, the SHA-256 of the file when sigfactory read it; and `digest`, the SHA-256 of the text. sigfactory adds the notes as comments at the ends of lines (`@type self`, `@implements`, `@type var`, `@type ivar`), so the text keeps every line and column of the file and the same code. A note that has to stand in a `def x = value` needs room, so that def is written `def x ; value`, with its `end;` in the blanks of the next line. A tool that runs the checker on the plain files reads none of the notes, so it cannot see the calls that only the notes resolve. Use a text only while the file still has the `original` digest.
- `apart` lists calls that reach no instance method of the app's controllers, though the checker may know no type for what they stand on, so `@hat.update` need not block a rename of the action `update`. `read` has the SHA-256 of each file the list was made from. Each row of `rows` has `owners`, the controllers and the modules only they hold; `calls`, the line and the column from 0 of each call by method name and path; and `assumes`, what the row takes for granted: that no gem hands a controller on under another name. It is no proof, so a tool that uses it has to print that sentence. The list is empty where the app hands a controller on itself, or may build any object from data, as `Marshal.load` does.
- `calls.json`: `{"version": 1, "files": [...]}`, the calls the checker found in the compiled files and the noted texts, with the signatures `check` reads. Each call has its place, its kind, and for a typed call the declarations it reached. A file the Steepfile does not check has the status `unread`.

They read the app again each time, as `check` does, and write the folder whole. A rename tool runs one again after it writes a file, to compare the calls before and after. They refuse a folder that holds files they did not write, and the app's root. `templates` writes the compiled templates whether `check_templates` is on or off; `checked` writes them only where it is on, as `check` reads them.


---

[Japanese](README.ja.md)

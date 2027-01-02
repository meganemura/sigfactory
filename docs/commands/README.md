# Commands

[sigfactory](../../README.md)

Run each command from the app's root.

## `sigfactory init`

Takes an app from nothing to its first check. Each step does only what is missing, so a second run writes nothing, and it prints one line for each thing it wrote or found already there. In a folder with no `bin/rails` and exactly one `*.gemspec`, it prepares the gem from its text and boots nothing. In any other folder with no `bin/rails` it writes nothing.

For an offline install, [check for extra copies of Git dependencies](../typing-session.md#1-establish-the-baseline-once) before running `init`. Ruby files left in `vendor/cache` can increase inference time and change the results.

Every 30 seconds, `init` prints the current stage and elapsed time to standard error. During inference it also prints the round number.

1. **Steepfile.** With no `Steepfile`, it writes one with a single target that reads `sig` and checks whichever of `app` and `lib` the app has. An existing `Steepfile` is never modified: if it reads no signature in `sig/sigfactory`, `init` prints the line to add.
2. **RBS collection.** It writes no `rbs_collection.yaml` and installs nothing: it never reaches the network. When the app has a collection of its own that is not installed, it prints `bundle exec rbs collection install` and continues.
3. **Custom attribute types.** With no `config/sigfactory.rb`, it writes one with a commented-out `Sigfactory.attribute_type` line for each attribute type sigfactory does not know, so the app can fill in two classes and uncomment it. In an app whose migrations have times as versions, as `rails generate` writes them, the file also sets `Sigfactory.check_migrations_after` to the newest version, so [the check](#migrations-that-already-ran) starts with the migrations generated from then on.
4. **Facts and signatures.** It writes the facts and signatures, as `sigfactory rbs` does.
   - When `init` wrote the `Steepfile` in step 1, it adds the standard libraries the app needs (such as `library "net-http"`) and prints the line. With an RBS collection, it adds each library that RBS ships signatures for, that the collection leaves out, and that the app leans on a class of (such as `Net::HTTP`). With no collection, it adds each library the booted app can call, so plain Steep reads what sigfactory reads (see [`sigfactory rbs`](#sigfactory-rbs)).
   - An existing `Steepfile` is not modified: for a target with no collection, `init` prints the `library` line that plain Steep needs, and a later run prints it again when the app comes to call another library.
5. **Baseline.** With no `.sigfactory/baseline.json`, it writes one, as `sigfactory baseline` does, and prints the diagnostics sigfactory rewrote and the count. When one already exists, it prints what `sigfactory check` would. When the app has a collection that is not installed, or the `Steepfile` reads no signature in `sig/sigfactory`, it writes no baseline and says why.

It ends with the files to commit and the two commands that matter from there. It exits 1 when it could not write the baseline, and 0 otherwise.

## `sigfactory allow` and `sigfactory disallow`

To read the models, sigfactory starts the app, so everything the app runs when it starts runs on your computer with your rights. sigfactory does this only in a folder that you have allowed. The first command in a Rails app says so and stops before it runs anything of the app, the `Steepfile` included:

- At a terminal it asks `[y/N]`, and goes on when you answer `y`.
- Anywhere else, as under a coding agent, it exits 2. Run `bundle exec sigfactory allow` once in the app's root, after you have decided to trust the app.
- In CI or a container, set `SIGFACTORY_ALLOW_BOOT=1` for the job. No other value allows anything, and neither does `CI=true`.

sigfactory asks once for each folder, and not again when the code, the gems, or sigfactory itself changes. The git worktrees of a repository share one permission with its main checkout: allow the app in any of them, and `sigfactory disallow` in any of them takes it back from all. sigfactory asks again for another app of the same repository, in a second clone, and after you moved the app.

The permission is a file in `$XDG_DATA_HOME/sigfactory/allowed/`, or `~/.local/share/sigfactory/allowed/`, that holds the path of the folder. sigfactory never reads one from inside the app, since an app could then bring its own.

What the permission does not cover:

- Bundler runs the app's `Gemfile` before sigfactory starts, and `bundle install` may run code of its gems. In a clone you do not trust, run neither.
- A folder stays allowed when you check out another branch there, and so does a new worktree. To read a stranger's branch, use a clone of its own.
- A gem with no `bin/rails` needs no permission, since sigfactory reads its code as text. Steep still runs its `Steepfile`.

## `sigfactory facts [--json]`

Boots the app, reads its models, and writes `.sigfactory/facts.json`. With `--json` it also prints the facts to stdout. When the app does not boot, it prints the app's own error and one line explaining the failure, and exits 1.

### Facts in git

The facts are a cache: sigfactory makes them again when they are missing or out of date. The first run in an app writes `.sigfactory/.gitignore`, which leaves out the facts, `.sigfactory/results.json` (the types from the method bodies), and `.sigfactory/cache/`. They change with most changes of the code, so in git two branches would often conflict there.

An app that committed its facts with an older sigfactory takes them out of git once. sigfactory may have changed them since the last commit, so `git rm` needs `-f`; `sigfactory rbs` makes them again:

```sh
git rm -r -f --ignore-unmatch .sigfactory/facts.json .sigfactory/facts .sigfactory/results.json .sigfactory/.gitattributes
bundle exec sigfactory rbs
git add .sigfactory/.gitignore
```

## `sigfactory rbs`

Writes `sig/sigfactory/` from the facts and the app's own signature files.

During a plain `rbs` run, standard error shows the stage and elapsed time
every 30 seconds and the duration of each completed inference round.
For Rails apps after three rounds, the estimate uses their running average and a range of
14 to 24 rounds observed on Rails apps. A run can end earlier or later.
The estimate covers only the rounds and excludes the final checks. It
returns to `unknown` if the run outlasts that range.

### Drafting during final checks

Run `bundle exec sigfactory rbs --preview` with type inference enabled.
After the rounds finish, stderr gives the path to a provisional copy in
`.sigfactory/cache/`. The command keeps running. Use the copy to plan edits
in a separate workspace. Leave the running project unchanged.

A preview may omit types, contain incorrect types or give a result that
the final signatures mark as `void`. Do not commit the copy, load it in a
checker or use it as evidence for a type. When the command succeeds, check
every draft against the final `sig/sigfactory/`. Discard the preview if the
command fails. You can delete the preview directory after use.

A run that reuses saved results or skips inference has no rounds to preview.
The preview needs Ruby with `fork` and cannot be combined with `--since`.

### Before a pull request

Run `bundle exec sigfactory rbs --since origin/main` from the app root.
Use a ref whose merge base with HEAD contains the generated files under
`sig/sigfactory/`. Fetch the branch and its history first. Turn on
`Sigfactory.infer_types = true` in `config/sigfactory.rb` for results from
method bodies and for the comparison of handwritten types.

The command writes the current signatures. It compares the merge base with
the files on disk, including staged, unstaged and untracked Ruby files that
Git does not ignore. The first diff shows edited methods. A second diff shows
methods whose signatures changed while their bodies stayed the same. For
example, changing how a price is displayed in the shop could give this diff.

```diff
# app/models/price_label.rb
 class PriceLabel
-  def amount: () -> Integer
+  def amount: () -> String
 end
```

Read the callers listed below the diff. If a method can now return `nil`,
check how those callers handle it. A type that only changed leaves the exit
status at 0. A type that is gone does not, as
[the next section](#places-that-lost-their-type) says.

- **1** means that a place lost its type, a new leak was found or a new
  untyped result has a suggested rewrite. For a leak without a rewrite, read the reason alongside the
  handwritten type. Fix the value at its source and rerun the command.
  For a suggested edit, check that the rewrite preserves
  the intended behavior. For a text query, `"#{params[:q]}"` calls
  `to_s` and treats a missing query as an empty string. Interpolation
  gives the expression a known String type even if the receiver of
  `to_s` is untyped. For a computed method name, a `case`
  can make the possible calls explicit. Rerun the command and check the
  resulting types as well as the exit status.
- **2** means the comparison could not run. Check the ref, the generated
  signatures at the merge base and the app's setup.
- **0** means the comparison found no lost type and no new leak, and has no
  suggested edit.
  Existing leaks can remain. Review the count of new untyped results that
  have no known rewrite before opening the pull request.

A leak is a place where a value may break a handwritten type under `sig/`.
Both sides use the current app's boot facts, project configuration and
libraries. Ignored runtime code is shared. New tracked and ordinary
untracked files are absent on the earlier side. A boot location in a
changed file is used there only if the method still matches at that line.
The comparison cannot reconstruct a previous schema, template
environment or dependency behavior. Run `sigfactory assumed --leaks` to
inspect the current promises. Test each value once. For example, to enforce
a promised `String` result, assign the parsed value to a fresh local.

```ruby
value = JSON.parse(text)
::Kernel.raise(::TypeError) unless ::String === value
value
```

Run the app's tests. A guard changes what happens on bad input. Keep the
promised type precise and handle invalid input at the boundary.
If the app may redefine `raise`, the checker cannot confirm that a guard
stops execution. The command reports the new leak, exits 1 and explains why it has
withheld the guard.

#### Places that lost their type

A result, a parameter or an instance variable that had a type at the merge
base and is `untyped` now fails the run, also where the change did not edit
it. Suppose that the shop reads its name from a file instead of a literal.

```text
Lost their type in the code that the change edits:

- lib/store.rb:9: the result of Store#read was `String` and is untyped
  from `JSON.parse(text)` (lib/store.rb:9), on a line of this change

Lost their type though the change does not edit them:

- lib/store.rb:11: the result of Store#label was `String` and is untyped
  from `JSON.parse(text)` (lib/store.rb:9), on a line of this change
```

The second line of each entry says where the value with no type comes from.
It starts with `not known:` where sigfactory cannot follow the value to one
line, and gives the reason that it stays untyped.

Start with the line that most entries name, and give the value a type there.
For a value that really can be anything, or where the code is right and
sigfactory cannot see it, there are two ways on.

- Copy the lines that the command prints at the end into a file under `sig/`.
  They hold the earlier types. sigfactory then checks the code against them,
  so a line that the code may break is a new leak and still exits 1.
- Write the signature with `untyped` in a file under `sig/`, with a comment
  that says why. The run passes, and prints how many such places there are.

A new line, typed or `untyped`, speaks for its one place, with what Rails makes
of a column and the copies that sigfactory writes of a method, as on a model's
relations or for a model below it in its table. Another method that only reads the value is a place of its own.

Some changes look like a loss and are none. A method that is gone, has
another name or moved to another class is not compared, and neither is a
place that had no type before. A type that became wider, such as
`Array[String]` that is now `Array[untyped]`, or a class that is now an
interface, is in the diff and does not fail the run. `void` gives no value to
a caller, so losing it does not count. Code under `test/`, `spec/`, `features/`
and `db/` is not compared. A method whose `def` is still there does count where
sigfactory writes no signature for it any more, as in a file that the change
takes out of the check, or one with no check that the method moves to.

sigfactory reads the methods of a library only where the code names them, so
such a type can go with the last call. The run says how many went and fails
nothing, since a place of the app that needed one is listed itself.

Another version of sigfactory, of a library's signatures or of Ruby can also
take a type away. Where the change edits only the files that name them
(`Gemfile`, `gems.rb` and their locks, `rbs_collection.yaml` and its lock,
`.ruby-version`, `.tool-versions`) and `.md` files, the code is as it was, so
the places are listed as taken by the gems or the Ruby and do not fail the
run. Where it edits anything else too, nothing says which of the two took a
type, and each place fails the run. To tell them apart, commit the gems first,
with the signatures that they give, and run `--since` that commit.

The comparison trusts the files under `sig/sigfactory/` at the merge base.
Commit them with each change. If they are older than their code, a loss of an
earlier change shows up in yours.

#### GitHub Actions

This example assumes the app uses SQLite, includes sigfactory in its bundle
and commits its generated signatures. Adapt the database step to the app.
The command prints source locations and snippets, so use a job whose logs
are visible only to people who may read the app.

```yaml
name: Review changed types
on: pull_request
permissions:
  contents: read
jobs:
  signatures:
    runs-on: ubuntu-latest
    env:
      RAILS_ENV: test
      SIGFACTORY_ALLOW_BOOT: "1"
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1
        with:
          fetch-depth: 0
          persist-credentials: false
      - uses: ruby/setup-ruby@95ef2b042f9d7a56d8268cba8559e2842e2ad01b
        with:
          bundler-cache: true
      - run: bin/rails db:prepare
      - run: bundle exec sigfactory rbs --since "$BASE"
        env:
          BASE: ${{ github.event.pull_request.base.sha }}
```

### When it boots the app

It reads the app again only when a file the facts depend on changed since they were written: `db/schema.rb` or `db/structure.sql`, a Ruby file the app's autoloaders load, `config/sigfactory.rb`, `config/application.rb`, or `Gemfile.lock`.

A change to one of the app's own signature files, the `Steepfile`, or `rbs_collection.lock.yaml` changes what sigfactory writes without booting the app, unless a signature file now names a class, method, or constant the facts were not asked about: only the booted app can say whether it has one. A change to a file the `Steepfile` checks that the autoloaders do not load (such as a test) also needs no boot, because sigfactory reads it from source on every run.

### Output and ownership

sigfactory owns `sig/sigfactory/`: it removes any file that no class produces any more, and a second run writes nothing. When one of the app's signature files does not parse, it prints the file and the parser's message, exits 1, and writes nothing.

### Result types from the method bodies

Where `config/sigfactory.rb` turns them on (`Sigfactory.infer_types = true`), `sigfactory rbs` writes the signatures, type checks the checked files, writes the types the checker gave the bodies of the app's own methods and the values written to their instance variables, and the types of the values every call passes to a method of an app, or to a private method or `new` of a gem, and checks again, until a round changes nothing or, after 12 rounds, one does more than add types. It prints one line with the count of methods, variables, and parameters it typed and the rounds it ran. It keeps the types in `.sigfactory/results.json`, so a run with nothing changed runs no round. See [Result types from the method bodies](../signatures/README.md#result-types-from-the-method-bodies). It then gives the parameters that are left [an interface of what their bodies ask](../signatures/README.md#parameters-with-an-interface-of-what-the-body-asks), which takes a few more checks of the same files, and prints how many got one, how many got [the class that Active Record takes](../signatures/README.md#the-class-that-active-record-takes), how many got [the type of the place they are handed on to](../signatures/README.md#the-type-of-the-place-it-is-handed-on-to) and how many others take any value. A parameter that a method keeps in an instance variable is [read on through the variable](../signatures/README.md#a-value-that-an-instance-variable-keeps).

### Library signatures and caching

`sigfactory rbs` reads the library signatures the `Steepfile` names, so it requires a `Steepfile`.

In a target that reads no RBS collection, it also reads the signatures RBS ships for each standard library the booted app can call, even when the `Steepfile` does not name it: a library with a file the app has loaded (such as `json` or `tmpdir`), and one that is a gem of the app's bundle (such as `bigdecimal`). The `Steepfile` on disk stays as it is, and `sigfactory check` reads the same libraries. The app is asked with those libraries declared, so the first read of an app with no collection boots it twice. A collection's lock names the standard libraries itself.

sigfactory caches what library signatures declare in `.sigfactory/cache/`, keyed by the path and content of each library signature file it reads, so it parses them again only when one changes (such as after a change to `rbs_collection.lock.yaml`). That folder has its own `.gitignore`, because the key names files by their place on one machine. With scarp, `sigfactory check` also keeps there what Steep said of the calls it asks Steep about, and asks again only when a signature, the `Steepfile`, a gem's version, or the code around such a call changes.

## `sigfactory check [--json] [--frozen] [--no-baseline] [PATH ...]`

Brings the facts and signatures up to date, then type checks the app with its `Steepfile`, in process. It prints each error and warning as `path:line:column: [severity] message`, then the count on stderr. It exits 0 when it printed none and 1 otherwise. Passing one or more `PATH` arguments limits the check to those files.

### Likely and needs review

A type checker reports what the types do not rule out, and some of that is right code: a value that may be `nil` by its type and never is where the line runs. So `check` prints the findings that are likely faults first, by kind, and the others under a line of their own:

```
Likely (1): a route to an action that its controller does not have. 329 graded in 6 real apps, none wrong.
config/routes.rb:2:0: [error] Type `::OrdersController` does not have method `edit`

Needs review (2): findings of these kinds can be wrong.
app/services/receipt.rb:4:24: [error] Type `(::Order | nil)` does not have method `total`
app/services/reminder.rb:4:51: [error] Type `(::Customer | nil)` does not have method `name`
```

A kind is likely because of a count, and the count is no proof. We ran `check` on eight Rails apps, four of which had no part in making the rules, and read each finding outside the tests with the code around it. A kind is on the list only where none of its findings was wrong, in either group of apps. When an app shows a wrong one, the kind leaves the list, so please report it.

| `likely` | Kind | Graded | Apps | Wrong |
| --- | --- | --- | --- | --- |
| `missing_action` | A route leads to an action, and the controller has no method, no template, and no `action_missing` for it. The address answers with an error or a 404. Leave such an action out with `only:` or `except:` | 329 | 6 | 0 |
| `deprecated_method` | A call of a method that its signature marks as deprecated | 4 | 3 | 0 |

282 of the 329 come from one app, and four findings are a small number, so the second line says `(a small number)` too.
A route needs review where the controller writes `initialize` or `process` itself, or takes templates from a folder that the app does not configure: Rails may answer it all the same.
A deprecated constant needs review: Ruby's signatures mark `DateTime`, and `DateTime.current` of Rails is right code.

Read the ones that need review too: many are real faults, such as a misspelled column.

- The exit code does not tell the two apart. Any finding that is printed gives 1.
- With `--json`, each finding has `likely`: a word of the table, or `null`. The order stays that of the files.
- Findings in `test/` and `spec/` always need review, since they were not counted.
- A gem or another plain project gets one list as before, since the count is of Rails apps.

### Baseline handling

When `.sigfactory/baseline.json` exists, `check` hides the diagnostics in the baseline and prints how many were hidden: `3 diagnostics (84 in the baseline)`.

- A diagnostic sigfactory rewrote is always printed, but for a read before the record is saved (kind `unsaved_read`), which the baseline holds.
- Unchecked code (below) is always printed too. So `check` can print diagnostics right after `baseline`, and says how many of them the baseline cannot hold: `2 diagnostics (84 in the baseline; 2 cannot go in it)`.
- When a file has more occurrences of a diagnostic than the baseline holds, the last ones in the file are printed.
- When the baseline holds a diagnostic that no longer occurs, or occurs fewer times, `check` prints how many and `run sigfactory baseline` on stderr, and does not fail.
- With a `PATH` argument, it judges the baseline for those files only: a run that did not check a file cannot know whether its entries still occur.

### Additional checks

- **Untyped calls (`Sigfactory::UntypedCall`).** With a baseline, each call whose receiver Steep types as `untyped` is reported as a warning: ``path:line:column: [warning] Steep cannot check the call to `METHOD`: its receiver is untyped``. Steep checks neither the method nor the arguments of such a call. The baseline records how many of these each file has per method, so new code cannot add one unnoticed, and a call that becomes typed makes the baseline stale. These are all the calls Steep cannot check (as `steep stats` counts them); `sigfactory unchecked` lists only the query calls among them, and why.
- **Unchecked code (`Sigfactory::NotChecked`, kind `not_checked`).** Code that Steep did not check is always reported as an error, regardless of `Steepfile` settings, and never goes into the baseline. Only [a migration that already ran](#migrations-that-already-ran) is counted in place of listed. Steep reports this as a hint or not at all, so a run could otherwise look clean where nothing was checked: a file that does not parse, a file Steep stopped on (one wrong `@type` annotation is enough), and a node Steep raised an error on. The message names the checker that ran, `scarp` or `Steep`.
- **False application signatures (`Sigfactory::FalseSignature`).** Claims in the app's own signature files that the booted app denies are reported as errors at the place the signature writes them. See [Where the app's own signatures are wrong](../diagnostics/README.md#where-the-apps-own-signatures-are-wrong). They have no kind, so the baseline holds them like any other unrewritten diagnostic, and fixing a signature makes the baseline stale. Passing a signature file path selects its findings.

### Migrations that already ran

`Sigfactory.check_migrations_after = 20250101000000` in `config/sigfactory.rb` splits the migrations by their version. `check` lists what it finds in the ones after it. For the ones up to it, it prints the number of findings alone, on stderr:

```
sigfactory: left out 15 diagnostics in migrations up to 20250101000000 (Sigfactory.check_migrations_after); name a migration to see its own
```

- The findings it left out do not change the exit code. With `--json` the line is on stderr too.
- `sigfactory check db/migrate/20240101000000_add_notes.rb` lists the findings of that file, whatever its version. A folder as `PATH` keeps the split.
- The baseline does not hold the findings it left out. After you add the line or change the version, run `sigfactory baseline`, or `--frozen` exits 2 for the entries that are gone.
- The version must be a number written at the top of the file, since sigfactory reads it from the text.
- The version alone decides. A migration that a branch brings later with a lower version is counted with the old ones: give it a new version, or name the file.
- A version that only counts the files of a folder, as `002_add_jobs.rb`, is not compared with a time such as 20250101000000. Its findings are listed, unless the same folder holds migrations with times too. Where the setting itself is such a count, it holds for every folder.
- A migration is a file with a version in its name whose class has the name of the file and inherits from `ActiveRecord::Migration`. Everything else in `db/`, such as `db/schema.rb` and the seeds, is always checked, and so are the tests of migrations and a migration that inherits from a base class of the app's own.
- The checker still reads the old migrations, so the types sigfactory writes do not depend on the version.

Where the app sets no version and `check` prints findings in migrations, it says how to set one.

### What the last line says

`check` ends with what is known of the values of the app's code, on stderr:

```
0 diagnostics
sigfactory: types of 153 places: 42 class or value, 0 interface, 9 void, 102 untyped; calls on an untyped value are not checked (sigfactory untyped lists why it has no type)
```

A place is a method's result, a parameter, or an instance variable. The counts stand apart, since they say different things:

- **Class or value.** The check holds each call on the value to a class, to `nil`, or to a literal. A list whose elements are not known counts here too, and so does a parameter shown to take any value (`top`).
- **Interface.** No class is known, and the signature names [the methods the value needs](../signatures/README.md#parameters-with-an-interface-of-what-the-body-asks).
- **`void`.** No caller reads the result.
- **`untyped`.** Nothing is known, so the check cannot tell a misspelled call on the value from a right one. Where a signature says `_May_need_title | untyped`, the code may ask `title` of the value on some runs. The check reads that as `untyped`, so the place counts here, and the line adds how many there are: `102 untyped (12 with a hint)`. sigfactory writes no such signature yet, so these are your own.

It counts the code in `app/`, `lib/`, and the other folders the app autoloads, with the signatures under `sig/`, your own among them. These are the places that [the dashboard](https://meganemura.github.io/sigfactory/) counts. With `PATH` arguments it counts those files alone. The line does not change the exit code. `sigfactory rbs`, `baseline`, and `init` print it too, and [`sigfactory stats`](#sigfactory-stats---json---frozen---evidence-path-path-) gives it by kind of place. `check --json` prints diagnostics alone, so a program reads the counts under `types` in `sigfactory stats --json`.

### What check takes for granted

A method of a model that Rails does not run before the row is written is checked as code of a saved record (see [Saved records](../rules/README.md#saved-records)). Nothing shows that the app never calls it on a record from `new`. So after the count, `check` says on stderr how many reads passed on that: `sigfactory: took 36 reads as reads of a saved record; sigfactory assumed lists them`.

- The line does not change the exit code, and the baseline does not hold these reads.
- It takes one more type check, with every such method read as code that runs before the write.
- With `--json` there is no line and no second check.

### Flags

- `--no-baseline` prints every diagnostic and leaves out untyped calls (an app typically starts with hundreds).
- `--json` prints one JSON object per diagnostic it would print as text: `path`, `line`, `column`, `severity`, `id`, `message`, and [`likely`](#likely-and-needs-review). Rewritten diagnostics also include `model`, `kind` (`missing_column`, `missing_association`, `wrong_type`, `unsaved_read`, or `needs`, which has no `model`), `name`, and `suggestion`. Code Steep did not check has `kind` `"not_checked"`.
- `--frozen` is for CI. The job sets [`SIGFACTORY_ALLOW_BOOT=1`](#sigfactory-allow-and-sigfactory-disallow). It holds the committed `sig/sigfactory/` to what `sigfactory rbs` would write, and changes no signature file. It exits 2 with the first file that differs, the Ruby, and the `RAILS_ENV` it ran in: `sigfactory: sig/sigfactory/order.rbs is not what sigfactory rbs writes here (Ruby 4.0, RAILS_ENV development); run sigfactory rbs and commit sig/sigfactory/`. It also exits 2 when the baseline holds a diagnostic that no longer occurs, so a baseline only shrinks. It reads the app again when the facts are missing or out of date, so CI needs what a boot of the app needs. Boot it in CI on the same minor version of Ruby and with the same `RAILS_ENV` as where you run `sigfactory rbs`: with `RAILS_ENV=test` an app has other routes and gems, and so other signatures. Commit `sig/sigfactory/` and `.sigfactory/baseline.json`.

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

## `sigfactory untyped [--all] [--json]`

Lists what sigfactory leaves untyped, why, and what the app can do about it, grouped by class or module. A reason that holds more than three entries is printed once, at the first of them, with three of the entries and how many it holds. `--all` prints each entry on its own line. `--json` prints one object per entry with `owner`, `subject`, `reason`, and `fix`.

A parameter that has [an interface](../signatures/README.md#parameters-with-an-interface-of-what-the-body-asks) and no class is not untyped. These come after the untyped entries of the app, one line each, with the reason no class is known:

```
Greeting parameter person of method heading has an interface alone, ::Sigfactory::_Needs_name, since its class is not known: the value passed at app/models/greeting.rb:10 is untyped
```

`--json` prints them last, as objects with `owner`, `subject`, `interface`, and `reason`.

## `sigfactory assumed [--json] [PATH ...]`

To keep the assumptions, leaks and their groups in one run, see
[the combined JSON report](../premise-roots.md#keep-the-evidence-behind-each-group).

Lists what `check` let pass on something it took for granted and cannot show. Nothing in the list is an error.

First come the types of library methods that sigfactory ships and the app gets, one line for each thing such a type takes for granted (see [Library methods with a checked type](../signatures/README.md#library-methods-with-a-checked-type)):

```
Rails.application: The application installed at boot stays the instance of the class found in the application file.
Rails.application: library values: no code replaces a value that a library holds in a way that hides the name of what it writes, such as a method name, a variable name, or a string of code that is put together at run time or handed on to the file that writes it, or a class reached without its constant
```

Where such a sentence does not hold in the app, copy it into `config/sigfactory.rb` as `Sigfactory.does_not_hold "..."`, and the types that rest on it stay untyped. The sentence that starts with `library values` is [the premise on values a library holds](../signatures/README.md#the-premise-on-values-a-library-holds), which many types share, so `grep` finds them all.

Then come reads of a record. A method of a model that Rails does not run before the row is written is checked as code of a saved record, so a `NOT NULL` column reads as non-nil in it (see [Saved records](../rules/README.md#saved-records)). Any method can be called on a record from `new`, though, and `assumed` lists each read that is `nil` then:

```
app/models/story.rb:88:11: Story#score can be nil if gone? runs before the record is saved. nil has no method <.
```

- It type checks the app twice: as `check` does, and with each of those methods read as code that runs before the write. It lists what only the second check reports, in those methods.
- A refused call on a column or an association is in the model's words, as above. Anything else, such as that value handed on as an argument, keeps Steep's words.
- A method is read this way only where `check` could read it so: a `def` in the model's own class body whose body starts on a line of its own. Code in a concern or in a parent class and an endless `def` are not in the list.
- Passing one or more `PATH` arguments limits the list to those files.

On stderr it prints the counts, such as `54 assumptions of the types sigfactory ships` and `36 reads taken as reads of a saved record`, and exits 0. `--json` prints one object per line: `method` and `assumed` for a type, and for a read an object with the fields of a `check` diagnostic; a read in the model's words has the kind `unsaved_read`.

Read the list before code starts to call a model's methods on records that are not saved, or to see how much the check leans on this. To make one of the reads safe, check for `nil` there.

## `sigfactory stats [--json] [--frozen] [--evidence PATH] [PATH ...]`

Reports how many values in the app's code have a type, which kinds of types it declares, type coverage, call coverage, and Verified RBS Generation coverage over the checked files, with counts, denominators, percentages, and scope.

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

- **Value coverage.** Of every place in the code that makes, reads, or binds a value, how many have a type: calls, reads of locals, instance variables, and constants, parameters, and more. It is the first of [the three central numbers](../metrics.md#the-three-central-numbers). [scarp](https://github.com/meganemura/scarp/blob/main/docs/coverage.md) lists the places from the text alone, so code that the checker skipped is counted too.
  - Only `typed` counts in the share. `interface` holds the name of an interface anywhere (`_ToStr`, `Array[_Reads]`), which names methods and no class (`Order & _Reads` is an `Order`, and typed), `partial` holds an `untyped` inside (`Array[untyped]`), and `unchecked` is a place the checker has no type for. A type that is wrong counts as well, and so do a type parameter and a type alias, which count by their names, also where the alias stands for `untyped`. The share is rounded down.
  - Literals and the names of classes that the checker knows are listed and stay out of the share, since the text alone says what they are. The line under the kinds gives the share with class names, and the one without any constant.
  - It counts the same files as `Types`. A file that could not be read is named, and templates are left out, with their number: the checker reads the Ruby that a template is compiled to, which holds code nobody wrote.
  - It needs scarp 0.4.11 or later, and prints `N/A` where Steep is the checker. It takes one more run of scarp. In `--json` it is `value_coverage`.
- **Types.** The declarations alone, each once, however often the code uses it. What is known of each result, parameter, and instance variable of the app's code, as [the last line of `check`](#what-the-last-line-says) counts it. In `--json`, `types` has `class_or_value`, `interface`, `void`, `untyped`, and `total` for all places, and the same under `results`, `parameters`, and `instance_variables`.
- **Type coverage.** Counts distinct application methods defined in the checked files (`methods_typed / methods`, matching `docs/metrics.md`). A method counts as typed when its RBS signature has at least one overload with a non-`untyped` return type. Untyped skeletons and partial signatures whose return type is `untyped` stay in the denominator as untyped.
- **Call coverage.** Sums `typed`, `untyped`, and `error` calls across all checked files and divides `typed / all`, matching Steep 2.2 `steep stats --format=csv`. File percentages are never averaged. If any checked file could not be typed, the output flags an incomplete run.
- **Verified coverage.** Reads a `verified-methods.json` report (format 1, default `.sigfactory/verified-methods.json`, or `--evidence PATH`) and reports `verified / generated` across all generated methods including skeletons. Evidence must match the current app name and git revision; missing, incomplete, or stale evidence prints `N/A` with a reason (and `null` in `--json`). Verification is never inferred from RBS, and the first two metrics work without Lean.
- **Zero vs. unavailable.** A measured zero prints `0.00%` (`0.0` in `--json`). An empty denominator or unavailable measurement prints `N/A` (`null` in `--json`) with a `reason`.
- **Flags.** `--json` prints a single JSON object for CI. `--frozen` holds the committed signatures to the app and changes none, as `check --frozen` does. Passing `PATH` arguments scopes value, type, and call coverage to those files.

## `sigfactory templates DIR` and `sigfactory checked DIR`

Write into `DIR` the texts the checker reads in place of the app's files, for a tool that renames methods, so it can tell which method a call reaches where the checker does not read the file as it is. A path in `DIR` names a file by its path from the app's root.

- `templates.json`: `{"version": 1, "templates": [...], "forwards": {...}, "noted": [...], "apart": {...}}`. Each template has `path` and `handler`, and `compiled`, the Ruby file its handler made of it (`<path>.rb`), or `reason` when the handler gave no Ruby without a render. `forwards` maps each method a view class declares in place of its owner's, as `helper_method` makes it, to the methods of the owners that answer it.
- One Ruby file per compiled template. Line N is the template's line N. Line 1 opens the view class and the method before the template's own line 1, and one closing line follows the last line.
- `noted` lists each Ruby file of the app that the checker reads with notes: `path`, the file; `text`, the noted text in `DIR` (`noted/<path>`); `original`, the SHA-256 of the file when sigfactory read it; and `digest`, the SHA-256 of the text. sigfactory adds the notes as comments at the ends of lines (`@type self`, `@implements`, `@type var`, `@type ivar`), so the text keeps every line and column of the file and the same code. A note that has to stand in a `def x = value` needs room, so that def is written `def x ; value`, with its `end;` in the blanks of the next line. A tool that runs the checker on the plain files reads none of the notes, so it cannot see the calls that only the notes resolve. Use a text only while the file still has the `original` digest. A file with a call that raises on nil is listed too, with its text as it is where it needs no note.
- `apart` lists calls that reach no instance method of the app's controllers, though the checker may know no type for what they stand on, so `@hat.update` need not block a rename of the action `update`. `read` has the SHA-256 of each file the list was made from. Each row of `rows` has `owners`, the controllers and the modules only they hold; `calls`, the line and the column from 0 of each call by method name and path; and `assumes`, what the row takes for granted: that no gem hands a controller on under another name, and the two premises on code outside the project that [the types from bodies](#sigfactory-assumed---json-path-) stand on. It is no proof, so a tool that uses it has to print them. The block of `create_table` and its kin is known to take the definition of a table. The list is empty where the app hands a controller on itself, or may build any object from data, as `Marshal.load` does.
  `within`, beside `rows`, lists the calls that stand on what a polymorphic `belongs_to` gives, as `comment.commentable.title`, which the checker leaves untyped. Each row has `classes`: every object there is nil or an object of one of them, or of a class below; and `calls` and `assumes` as above. So such a call reaches only what the app's models answer. A name that a `delegate` line of the model hands on to the association, as in `delegate :title, to: :commentable`, is such a call too, and stands at the place of its symbol. It is empty where a text of the app may put another object into an association, or where a class that is no model answers `polymorphic_name`, or where a text writes or names a class whose objects stand in for a record, as a presenter that gives the record's class as its own. Both lists hold for the files as `read` names them: a tool that finds another text, or a Ruby file that is not there, has to drop them.
- `calls.json`: `{"version": 1, "files": [...]}`, the calls the checker found in the compiled files and the noted texts, with the signatures `check` reads. Each call has its place, its kind, and for a typed call the declarations it reached. A call with no type on a value that may be nil (`Order.find_by(note: "gift").customer`), or behind such a call, also has `past_nil` where nothing gives nil the method: the same fields as the checker gives them once nil raises there, with `raises_on_nil` on the call that nil itself may get. It is no check of a new name: a tool that renames the method has to see that nil does not answer the new one, and that no code reads the name in the exception. A file the Steepfile does not check has the status `unread`.

They read the app again each time, as `check` does, and write the folder whole. A rename tool runs one again after it writes a file, to compare the calls before and after. They refuse a folder that holds files they did not write, and the app's root. `templates` writes the compiled templates whether `check_templates` is on or off; `checked` writes them only where it is on, as `check` reads them.


---

[Japanese](README.ja.md)

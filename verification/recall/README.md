# How many real faults does `check` find?

A run with no false finding is easy to reach: report nothing. So the number of false findings is always read beside the **recall**: of the faults that are really in a program, the share that `sigfactory check` reports.

This folder measures it by planting. One small mistake goes into a copy of a Rails app, `check` runs, and a finding that was not there before counts as found. The kinds of mistakes, their number, and the way a place is chosen are fixed here before anything is measured, so that they do not lean towards what sigfactory is good at.

## The kinds

The kinds come from two lists, neither of which asks what a type checker sees:

- the ways a call fails in Ruby and Rails: `NoMethodError` on nil and on an object, `NameError`, `ArgumentError`, `TypeError`, an unknown attribute or column, a record that is not there. nil and an unknown name in a view are among [the ten errors that the most Rails projects meet](https://rollbar.com/blog/top-10-ruby-on-rails-errors/); the others of the ten, such as a time-out or a missing route, are no mistake in one line of code
- what a writer gets wrong in a call: its name, its arguments, the order of them, the value handed on

| Group | Kind | What is planted |
| --- | --- | --- |
| Names | `method_unknown` | A method called on an object gets a name that the app spells nowhere |
| | `method_borrowed` | A method called on an object becomes another method that the app calls on some object, with as many arguments |
| | `helper_unknown` | The same as the first for a call with no receiver |
| | `constant_unknown` | A constant gets a name that the app spells nowhere |
| | `key_unknown` | A keyword, or a key of a hash that a call takes |
| | `symbol_unknown` | A symbol that a call takes |
| | `ivar_unknown` | An instance variable that is read |
| Number of arguments | `argument_missing` | The last positional argument goes |
| | `argument_extra` | One more positional argument |
| Value of an argument | `argument_class` | A literal stands in the argument's place, of another class where the argument is a literal too |
| | `argument_nil` | nil stands there |
| | `arguments_swapped` | Two neighbours change places |
| nil | `guard_removed` | `&.` becomes `.`, or a test or a default that kept a nil away goes |
| | `lookup_loosened` | A lookup that raises becomes one that gives nil: `find` to `find_by`, `first!` to `first`, `fetch` to `[]` |
| Mixed up | `local_mixed` | Another local in sight is read |
| | `result_lost` | A line that logs is put behind the last line of a method, so the method returns something else |

Each kind gets the same number of places. No weight by how often a kind occurs in practice is claimed, because nobody has counted that for Ruby. So read the table of kinds first, and the total as the average over kinds.

A mistake in the logic alone (a wrong comparison, a wrong text, a missing feature) is on no list. A type cannot show it, and the total does not speak of it.

## Choosing the places

`recall.rb plan` lists every place of every kind in the Ruby files and the ERB templates under `app/` and `lib/`, and a random generator with a seed picks from each kind. A person picks nothing and drops nothing. The seed is written before the first run and is not changed after one.

A change that no longer parses is no place. Two places of one kind may stand in one file.

## What counts

Each planted mistake runs through the app's own tests, apart from `check`:

| Outcome | Meaning | Counted |
| --- | --- | --- |
| `boot` | The app does not start any more, so starting it shows the mistake | Shown apart |
| `raises` | An exception starts in the code of the app where none did | Yes |
| `wrong` | Nothing raises, but the app does something else | Yes |
| `same` | Nothing that the app does changes | Shown apart, never in the share |
| `unsure` | Neither the tests nor a reader could tell | Shown apart |

An answer such as 404 that Rails makes of an exception is an ordinary answer: it is `wrong` where the app gave another one before, and no `raises`. A changed line of the log is `wrong` too, at the level that production writes.

Where a test fails, the tests decide between `raises` and `wrong`. Where all pass, someone reads the code and decides, without seeing what `check` said.

The headline is

    recall = found / (raises + wrong)

and the share over `raises` alone stands beside it, since a checker can only promise something there.

A mistake is **found** when `check` gives at least one finding that the unchanged app does not give. Findings are compared by file, kind, and message, without the line. Where sigfactory tells confirmed findings from the others, both shares are given.

## What the number does not say

- It is for one app, one seed, and planted mistakes. Mistakes that people make are harder than some of these and easier than others.
- A small sample moves a lot. The report gives the 95% interval (Wilson). With 6 places a kind, a single kind only shows a tendency.
- Numbers with types from bodies on and off, with other flags of the checker, or with another list of kinds are not the same number.

## Running it

`APP` is a copy that nobody else uses, since `run` changes its files and puts them back. For an app other than the Shop, follow [the approved apps](../targets/APPROVED_APPS.md): in a box with no network.

```sh
ruby verification/recall/recall.rb plan APP --seed 20261230 --each 6 > plan.jsonl
ruby verification/recall/recall.rb run APP plan.jsonl OUT -- COMMAND ...
ruby verification/recall/recall.rb score plan.jsonl OUT --base BASE.jsonl --verdicts verdicts.jsonl
```

`run` plants each mistake in turn and runs `COMMAND` with `RECALL_OUT`, the folder of that mistake. The command writes there:

- `check.jsonl`: what `sigfactory check --json --no-baseline` prints, and no such file where it could not start
- `test.txt`: what the app's tests print

Give `--base` the output of the unchanged app. An empty file means the check found nothing. A missing baseline or a check that printed even one `Sigfactory::NotChecked` stops scoring. Repeat a stopped check before scoring again.

Where some tests fail in the unchanged app too, as those that want a network do, give `score` their output with `--base-tests test.txt`. A test that fails there says nothing of a mistake.

It ends with an error only where the run itself broke off, as when a process was killed for lack of memory. Such a mistake is run again and never counts as `boot`.

A mistake whose folder has the file `done` is not run again. So a run that was cut off goes on, and `--part I/N` splits the work over several copies.

`verdicts.jsonl` holds a line `{"id": 7, "outcome": "same", "why": "..."}` for each mistake that the tests did not notice. `score --unread` lists those that still need one, with the place and the change and without the findings.

The plan, the outputs, and the verdicts name lines of the app. For an app other than the Shop, only the totals may be published.

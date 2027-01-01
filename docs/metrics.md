# Metrics

These are the numbers that say how far sigfactory is from [the goal](goals.md#the-goal).
Each run of [the Targets workflow](../.github/workflows/targets.yml) writes them for each target application, under `kpi` in the target's document (`verification/targets/numbers.rb`, from `verification/targets/kpi.rb`).
`keep_runs.rb` copies `kpi` into the row of the target in `index.json` on the `targets` branch, so a chart reads one file.

## Rules for every number

- A number that the run cannot give is `null`, and its group names why under `reasons`, by the key of the number. A missing number is never zero.
- `kpi.version` says which definitions the numbers follow. It goes up when a definition changes, so a chart never joins two meanings.
- The numbers come from what the run already holds. `kpi.rb` runs nothing and writes nothing, so a kept run folder gives the same numbers again.
- `health` holds the exit status of the run (`run`), of the gem on a copy of the target (`gem`), and of `renamable.rb` (`renamable`). Read it first: a group whose step failed is all `null`.

## The three central numbers

The words of this section, in English and Japanese, are in [Terms](terms/README.md#the-three-central-numbers).

For now the work follows three numbers, read side by side, since each can be raised by spoiling another:
a type that is wrong raises the first and lowers the second, and a check that reports everything raises the third and says little.

| Number | What it asks | State |
| --- | --- | --- |
| [Coverage](#coverage) | Of all the values in the code, how many have a type? | 44.9% of 31,538 places over the four targets, by `sigfactory stats` on 2026-12-30 with types from bodies |
| [Truth](#truth) | Of the types written, how many hold when the application runs? | Defined; first runs by hand |
| [Recall](#recall) | Of the real faults in the code, how many does `sigfactory check` report? | Defined; first measurement running |

### Coverage

Every place in the application's own code that makes, reads, or binds a value is counted: calls, reads of locals, instance variables, and constants, parameters, names a pattern or a multiple assignment binds, and literals.
`scarp` lists the places from the text alone, before it looks at a type, so code that the checker skips is still counted ([its rules](https://github.com/meganemura/scarp/blob/main/docs/coverage.md)).

- A place is `typed` where its type holds no `untyped`, `partial` where it says something and holds one (`Array[untyped]`), an `interface` where it holds the name of one, which names methods and no class, and `untyped` otherwise. An interface joined with a class (`Order & _Reads`) is `typed`, since the class is known. Only `typed` counts in the share.
- Literals and the names of classes are shown apart and never in the share, since the text alone says what each one is.
- Two shares stand beside it: with class names counted (49.8% in the same run), and without any constant (44.5%). Every share is rounded down.
- Templates are left out, with their number beside the share, since the checker reads the Ruby they are compiled to. Each file that could not be read is named.
- A type can be wrong and still count here. That is what the second number is for.

`sigfactory stats` prints it as `Value coverage`.
It is another count than [the type slots](#the-type-slots-slots), which are the declarations alone: a method's result, a parameter, an instance variable.

### Truth

One counted thing is a [type slot](#the-type-slots-slots) of the application's own code (a method's result, a parameter, or an instance variable) with a class or a value for its type.
The application's tests run, and each value that reaches the slot is held to the type written there.

- The denominator is the typed slots that a value reached. The numerator is those where every value was of the type, in full or as far as it could be asked: an `untyped` inside a type and an empty list settle nothing.
- Shown apart, and never counted as right: slots that no value reached, slots where what came settles nothing, slots that only the tests' own objects broke, interfaces, and `void`.
- Derived and hand-written types are counted apart.
- A union with a member that no value was of counts as maybe too wide, never as an error.
- No type is made from what was seen.

It asks of slots, while coverage asks of every value, so the two shares have different denominators.

### Recall

Recall is measured by planting: one small mistake goes into a copy of the application, and it counts as found when `check` gives a finding that the unchanged application does not give, compared by file, kind, and message, without the line.

- The denominator is the planted mistakes that change what the application does: an exception starts in its code (`raises`), or it does something else (`wrong`). The application's tests decide, and where they all pass, a reader who does not see the findings.
- Shown apart and never in the share: changes that break nothing, changes that keep the application from loading, and ones that nobody could tell.
- There are 16 kinds of mistake (names, arguments, nil, values mixed up), with the same number of places each, picked by a seed. The number claims no weight by how often a kind occurs. The share over `raises` alone and the average over the kinds stand beside it.
- It has two values, for all findings and for confirmed findings alone, each with a 95% interval and the number of false findings beside it.

## A. Rename (`rename`)

The share of the application's methods that tydy renames with sigfactory's signatures alone ([safe renames](goals.md#safe-renames)).

| Key | Meaning |
| --- | --- |
| `methods` | The methods `renamable.rb` asked tydy about |
| `fixed_names` | Those whose name is fixed from outside the code: an action a route names, `initialize`, a hook a library looks up by name |
| `renamable` | The methods tydy renames, with or without other assumptions |
| `free_renamable` | The renamable methods whose name is not fixed from outside |
| `share_of_all` | `renamable / methods` |
| `share_of_free` | `free_renamable / (methods - fixed_names)` |
| `goal_share_of_free` | The goal for `share_of_free`: 0.9 |

A method that tydy renames only if no gem hands a controller on ([the question](open-questions/controllers-kept-by-gems.md)) is in neither share and counts as not renamed. `summary.json` of the rename and the table of runs give such methods as `renamable_on_gems`.

## B. Check lines (`check`)

The goal is that every line `sigfactory check` prints is true: false lines are zero.

| Key | Meaning |
| --- | --- |
| `lines` | The lines with every switch on: `infer_types` and `check_templates` (`full_check.rb`, in the daily run) |
| `places` | The places of those lines: a line that one finding repeats at other places counts once in `lines` and at each place here |
| `real`, `false`, `unsure`, `asks`, `ungraded` | The places by the verdict the ledger of graded check lines gives them. They add up to `places` |
| `switches_off` | The lines with every switch off, as an app gets them after `sigfactory init` |
| `types_from_bodies` | The lines with `infer_types` on. The key keeps the switch's old name, so the history stays one line |

The ledger (`verification/targets/ledger.rb`) names places of the application, so it is kept in private. The daily run does not read it, and these keys are null there with the reason; a run by hand gives the counts.
Use `asks` when the checker asks for a type. A graded `Ruby::UnannotatedEmptyCollection` marked `false` also counts as `asks`. `check` leaves such a request out where it names no mistake, so most verdicts of that kind are of older runs.
A place keeps its verdict while its file, its diagnostic, its column from the first non-blank character, and the text of its line and the lines on each side stay the same; the line number is not part of it.
So a line that moved keeps its verdict, and a place whose code changed is `ungraded` until someone grades it again.
A place in a template at line 0, whose line the template's handler did not give, stands on the text of the whole file.
To grade, run `full_check.rb` on your own copy of the target (a run publishes no places), list the ungraded places of its output with `ledger.rb ungraded`, fill in `verdict` (`real`, `false`, `unsure`, or `asks`), `cause`, and `ticket`, and load the table with `ledger.rb add`.

### The tests (`check_tests`)

The same keys as `lines`, `places`, `real`, `false`, `unsure`, `asks`, and `ungraded` above, for the places in `test/` and `spec/` only, with `check_tests` on too (`full_check.rb --tests`, after the app's check).
They stay apart from `check` until they are graded, so the goal does not move with lines no one has read.
The ledger keys them as it keys the app's, and `numbers.rb` says how long that check took (`full_check_tests.seconds`).

### Everything on (`everything_on`)

The renames and the check lines with everything on that the run turns on at once: `infer_types`, `check_templates`, and `check_tests`, with the rename stage reading the tests and the compiled templates of that check.
The daily run already makes these numbers: after the check of the tests, it renames again on the files and signatures of that check (`renamable_tests` in the run's document).
So this group adds no pass of its own.

| Key | Meaning |
| --- | --- |
| `methods`, `fixed_names`, `renamable`, `free_renamable`, `share_of_all`, `share_of_free`, `goal_share_of_free` | As in `rename`, from the second rename |
| `switches` | The switches that were on |
| `check_lines`, `check_places`, `check_real`, `check_false`, `check_unsure`, `check_asks`, `check_ungraded` | `check` and `check_tests` together. A count is the sum where both sides have it, and `null` otherwise |
| `seconds` | What the second rename adds to the job (the `rename_tests` and `renamable_tests` steps) |

`share_of_free` here and in `rename` do not ask about the same names: once the templates are read, a name that a template holds is no longer fixed from outside.

## C. Hand-written signatures (`hand_written`)

| Key | Meaning |
| --- | --- |
| `signature_lines` | Lines of the application's own `sig/**/*.rbs`, outside `sig/sigfactory/`, that are neither blank nor a comment |
| `methods_typed` | The application's methods that sigfactory types with types from bodies on |

## D. Types (`types`)

With types from bodies on: `methods` and `methods_typed`, `ivars` and `ivars_typed`, and `untyped_calls`, the calls in the checked code whose receiver is still untyped.

### What the types stand on (`gamma`)

A typed method is derived: sigfactory's rules worked its type out. Neither count below says that Lean proved the rules that gave the type.

[`gamma_split.rb`](../verification/targets/README.md#split-the-typed-methods-by-the-hypotheses-they-stand-on) writes the signatures again in a copy of the app whose config withdraws every hypothesis a shipped contract assumes, and compares the methods the gem's own rounds type in the two copies.

| Key | Meaning |
| --- | --- |
| `methods_typed` | The methods the gem's rounds type, with types from bodies on |
| `unconditional` | Of those, the methods still typed with every hypothesis withdrawn: they stand on the booted app's facts and the core and standard library signatures alone |
| `conditional` | The methods typed only while the hypotheses hold |
| `hypotheses` | The sentences the shipped contracts assume, all withdrawn in the second copy |
| `typed_only_withdrawn` | Methods typed only with the hypotheses withdrawn; withdrawing a premise should never add a type, so this is 0 |

The counts are of the gem's rounds, not of `own_results.rb`, so `methods_typed` here can differ from the one of `types`.

### The type slots (`slots`)

A type slot is a place in the app's own code that can hold a type: a method's result, a parameter, or an instance variable.
The job writes `slots/slots.json` under `own_results.rb`'s folder, and this group keeps these keys of it; without the file each key is null with the reason.

| Key | Meaning |
| --- | --- |
| `total` | Every slot of the app's own code. A class that only files under `db/` define, such as a migration, is left out |
| `typed` | The slots the gem writes a type for, with types from bodies on |
| `interface` | The slots with no class whose signature names only the methods the value needs. `typed` leaves them out, and `causes` counts them, since a cause still keeps the class unknown |
| `by_kind` | `total`, `typed`, and `interface` for each kind: `results`, `parameters`, `ivars` |
| `gamma` | Of the typed slots, `unconditional` (on the booted app's facts and the core and standard library signatures alone) and `conditional` (also on a hypothesis a shipped contract assumes); the two add up to `typed` |
| `causes` | For each cause that keeps a slot untyped, its name (`cause`), the slots it keeps untyped (`untyped`), and the slots it alone keeps untyped (`freed_alone`), where removing that cause may reveal another one. A published cause names nothing of the app: every library method with no type counts as one cause, and so does every reason of no known kind. The full table is in `slots.tsv` of a run by hand |

### Where the slot types came from

Use the same Ruby sources (including any edits), target revision, lock, tool revision, checker and inference settings in two fresh copies. Generate once without the agent's RBS and again with it. Record both revisions and the source digest with the result. The [comparison](../verification/metrics/slot_origins.rb) takes one source inventory and three lists of RBS texts. Pass the first run's generated signatures as `rules`, and the second run's generated and agent-written signatures separately as `generated` and `hand`.

Count application declarations by owner, method and parameter position, by method for a return, or by owner and name for an instance variable. Count an interface and a `void` result as having a type. Divide each of the following counts by the number of slots in the second run. They exhaust that inventory.

| Count | Condition |
| --- | --- |
| `untyped` | The second run has no type here |
| `rules` | Both runs have a type here, even if the agent wrote one too |
| `direct` | Only the second run has a type here and the agent's RBS alone supplies one |
| `indirect` | Only the second run has a type here and the agent's RBS alone supplies none |

The comparison measures presence. It does not establish that the two types agree or which individual signature caused an indirect gain. Report overlap, slots that lost a type, and positions unique to either inventory separately. For instance, a delegate can expose different parameter positions in the two runs.

Report `missing_interfaces` and `affected_places` beside the four counts. A hand signature can refer to an interface from an earlier generation. The comparison counts distinct absolute `::Sigfactory::_Needs_*` names in hand-written slot types that have no declaration in the second run's signatures. It counts each affected place once, including when the name occurs inside a container. These warnings leave the four counts unchanged. A zero count says nothing about other names or whether a declared interface has the required methods.

The daily `generation.jsonl` sample already measures the rules alone with inference in `on`. Add `on.total.typed` and `on.total.interface` once, since `typed` includes `void`. This gives a standalone baseline. A paired breakdown needs the matching second run and the slot identities. These declaration shares are separate from Value coverage.

## E. Refusals (`refusals`)

| Key | Meaning |
| --- | --- |
| `refused` | The methods tydy refuses to rename |
| `by_group` | Those methods by the first group of reasons that applies: no type, a file the checker did not read, a type too wide, a name fixed from outside |
| `freed_if_one_kind_went_away` | For each kind of reason, the methods that kind alone holds back (`refusal_sets.json`) |

## F. Code read (`read`)

| Key | Meaning |
| --- | --- |
| `ruby_files` | The `.rb` and `.rake` files of the target's checkout, outside `vendor`, `node_modules`, `tmp`, `log`, and `.git` |
| `ruby_files_read` | Those the checker typed (`calls.json` of `renamable.rb`) |
| `templates`, `templates_compiled` | `null`: only the templates mode of a compare run compiles the templates |
| `routes_compiled` | `null`: the checker does not read compiled routes yet |

## G. Trust (`trust`)

What the gem and `verification/` stand on, read from the sigfactory commit the run measured. It is the same for every target of a run.

| Key | Meaning |
| --- | --- |
| `shipped_contracts` | The contracts in `lib/sigfactory/contracts/` |
| `contracts` | The contract folders discovered by `Contracts.all` |
| `shipped_contracts_by_gem` | The shipped contracts of each gem, by the gem their name starts with |
| `lean_models`, `lean_theorems`, `lean_sorry`, `lean_axioms` | As [the daily metrics](../verification/metrics/README.md) count them |
| `lean_theorems_by_part` | The Lean theorems of each part of `verification/`: `lean` (the rules of the pipeline), `contracts/gems/<gem>`, `contracts/shapes` (the rules on Ruby's own shapes), and `contracts/shared` |
| `premises` | The counts of `verification/metrics/premises.ratchet.json`, which may only go down |

## H. Speed (`speed`)

| Key | Meaning |
| --- | --- |
| `facts_seconds` | `sigfactory facts` with no cache of an earlier run: the boot and the reading of the app. Like the three rows below, it is timed with `infer_types` and `check_templates` on and the checker scarp, on the runner of the gem's job |
| `rbs_cold_seconds` | The first `sigfactory rbs` after that |
| `rbs_warm_seconds` | `sigfactory rbs` again with nothing changed |
| `check_seconds` | `sigfactory check --frozen` after that |
| `stage_seconds` | The sum of the steps of `run.sh` (`stages.tsv`, without the job's own `job: ` lines after it). Steps that run side by side each count, so it can be more than `job_seconds` |
| `job_seconds` | From the start of the run to the end of `numbers.rb` |

## Verified RBS Generation coverage

The Targets workflow checks the prepared application in each kept
shipped-off gem job and the shop in the CodeTriage pipeline job.
The numbers job adds only aggregate counts to `kpi.verified_rbs` and
`kpi.shop_rbs`. The targets branch keeps these in `kpi.jsonl`. The
[overview](https://meganemura.github.io/sigfactory/#verified) shows
the latest successful reviewed shop result, or the dated reference
measurement in `verification/metrics/shop_reference.json` until one exists.
The verification badge divides by all generated shop methods. A failed
latest reviewed comparison makes that badge unavailable. History labels
pending runs and failures, and includes up to 30 measurements per app.
Apps with no report have no coverage value.

To reproduce a measurement, run from the sigfactory checkout
with the verifier bundle and Lean on PATH.

```sh
bundle exec ruby verification/metrics/verified_rbs.rb > shop-coverage.json
bundle exec ruby verification/metrics/verified_rbs.rb /path/to/prepared/app
```

The default is the invented shop. For another trusted application use
a checkout with fresh facts from `sigfactory rbs` and its checker
dependencies available. The command reads existing facts and checked
sources. It measures a fresh base Writer run with the workspace's
contracts and writes. It does not replay inference rounds or inspect
the signatures already on disk. Stale facts give a stale measurement.

The [Lean comparison](verified-rbs-generation.md#current-scope) must pass
before the command prints JSON. A failed check, four-minute workflow timeout or unsupported partial
overload assembly stops the run. A missing measurement must stay missing.

Count distinct keys by owner, instance or singleton, and method name.
An overload list counts once. Both fractions count the same direct
survivors whose candidate, withdrawal and exact emitted overloads passed
the comparison. The `verified` array lists those keys.

| Field | Denominator | Shop at dd1b1f29 |
|---|---|---|
| `contract_methods` | Surviving contract keys without an existing direct declaration | 417 / 508 (82.09%) |
| `generated_methods` | All distinct parsed method definition keys, including interfaces and untyped skeletons | 417 / 11,320 (3.68%) |

The second count excludes attributes and aliases without an explicit
method definition. Neither fraction measures runtime correctness or
how often an application calls these methods. A zero denominator yields
a null percentage. Counts under other proofs do not enter this metric.

At that baseline the remaining 91 contract keys are listed by path. The 88 registry keys
include 11 also rendered on a record interface. The remaining 3 interface
keys appear only in `record_interface`. The two lists never overlap.
The baseline describes this fixture and commit only. The raw report now
lists checked logical-to-physical mappings in `record_routes`. This is
evidence, not another bucket to add to the totals. A routed Registry method
without a complete argument check remains in `registry`.

### The per-method report

`verified_rbs.rb --methods FILE` also writes `verified-methods.json`, one
row per method key, after the same Lean check. `coverage.sh` writes it
beside each count as `NAME-methods.json`. It names methods, so the Targets
run publishes the one of the shop alone, in the
`verified-methods-shop-codetriage` artifact.

| Field | Meaning |
|---|---|
| `format` | 1 |
| `app`, `revision`, `app_revision`, `app_root`, `fixture` | The app, the sigfactory commit that measured, the app's commit, the app's folder in its repository (empty at the root), and the shop fixture's tree |
| `measured`, `failure` | A run that did not finish says why and has no `methods` and no `totals`, never zeros |
| `methods[].key` | `Owner#name`, or `Owner.name` for a singleton method; an overload list is one key |
| `methods[].emitted_key`, `output`, `definitions` | The definition written for it (the key itself, or `Owner::_Record#name` when only the record interface has it), its file and line, and how many definitions have that key; `null` when nothing is written |
| `methods[].sources` | Every rule that gave it: `contract:<name>`, `registry:<kind>`, `interface:_Record`, `writer:base` (the Writer without contracts gives it), or `writer:with_contracts` (only a run with contracts gives it, no typed row claims it, and `--attribute` did not find the contract) |
| `methods[].status` | `verified`, `checked`, `unchecked`, `failed`, or `unknown_origin` |
| `methods[].unmet` | The obligations left: `argument_shape`, `overload_completeness`, `registry_correspondence`, `interface_correspondence`, `not_eligible`, `withdrawn`, `declared_by_app`, `no_contract`, `expansion_correspondence` (a definition a contract writes beside its typed rows, such as one per adapter statement, which no Lean check covers yet), `origin`; empty only when verified |
| `methods[].evidence` | For a verified key: the theorem (`Withdrawal.Candidates.verified_on`, `Withdrawal.RegistryShape.verified` or `Withdrawal.RecordEmission.verified`), the checkers it stands on, the sigfactory revision, the overloads in order, and the contract's assumptions as `<contract>.assumed.<n>` |
| `totals` | `generated`, `contract`, and `verified`, equal to the two fractions above, and the rows by status |

The assumptions of a row are the ones its contract states. An empty list
does not mean that nothing is taken on trust: which class answers a call
in the booted app, the reading of the gem's source into premises, and the
checker's own rules are inputs of every verified row
([Verified RBS Generation](verified-rbs-generation.md#current-scope)).

`sigfactory stats --evidence FILE` counts from this report only when it
names the same app, by name and by folder, at the same full commit, and the same sigfactory commit
where sigfactory runs from a checkout, with totals that can be true. The
commit does not cover edits made since, so the output names the commit.

`--attribute SECONDS` finds the contracts that a definition no typed row
claims stands on: it writes the signatures without a group of contracts,
halving the group while the definition goes away or changes, and names
each contract it ends on under `sources`. A definition that any one of
several contracts writes stays `unknown_origin`. `attribution` says how
many runs it took and whether it finished before the time ran out
(`--attribute-until SECONDS` ends it that long after the command started;
`coverage.sh` ends it at 200 seconds, inside its timeout). The shop needs
53 runs. `--app NAME` names the app where the folder's name is not it, as
`coverage.sh` does with the Targets target.

The run stops when the totals or the verified keys differ from the
aggregate report. Slot counts stay in `slots.json`; a page may join the
two on `app`, `revision`, and `key`.

## The dashboard

[The pages workflow](../.github/workflows/pages.yml) draws these numbers on [the project page](https://meganemura.github.io/sigfactory/) on each push to main, after each Targets or Samples run on main, once a day, and by hand. It measures nothing itself, so a push is on the site in minutes.
`verification/metrics/dashboard.rb` reads `kpi.jsonl` on the `targets` branch: one line per main run, written by `keep_runs.rb` and never trimmed, so the charts go back further than the twenty kept runs.
The page is in English at the root and in [Japanese](https://meganemura.github.io/sigfactory/ja/) under `ja/`, with a switch at the top right of both. `japanese.rb` makes the second from the first with the sentences of `page.ja.txt`, so both show the same numbers.
The page draws at most ten charts, chosen to say what sigfactory gives an app, with one line per target:

- Type slots: the share of the slots with a type, with a goal of 100%, and under it the counts by kind, what the typed slots stand on, and each cause with the slots it alone keeps untyped in each target (`slots`).
- Types: the share of the app's own methods with a type (`types`), with what the gem's types stand on under the first (`gamma`).
- Truth of the check: the false findings and the share of places with a verdict, on the app and its tests together (`everything_on`).
- Reach: the share of Ruby files the checker reads (`read`).
- Evidence: the shipped contracts and the Lean theorems (`trust`), which are the same for every target, each with the latest count split by gem or by part.
- Safe renames: the two renamable shares of free names, folded under the charts.

Above them, "How much of my app gets typed?" shows the samples that [the samples workflow](../.github/workflows/samples.yml) takes on main when the code changes, for each app with `infer_types` off and on: a table each for the newest, and two charts per app over time, for the places with a type and for the typed calls.
`verification/metrics/keep_samples.rb` keeps each sample of main in `generation.jsonl` on the `targets` branch, one line for an app at a sigfactory commit, and a new sample of the same commit takes the place of the old one.
The off and on lines run scarp as a user does. "Every finished form on" also turns on, for what `check` reports, the flags of scarp that sigfactory leaves off, and `scarp_flags` of the line names them.
The lines are named by the setting and not "default", so a change of the default moves no line. The page's tables and shares take each app's last whole sample from this file and name its commit, which can be older than the page.
A measurement takes over an hour. One that has started always ends, and of the pushes meanwhile only the newest is measured after it. In the charts over time, a commit where the app was not measured is a gap, and a vertical line marks where the app's revision, its patch, or the files counted changed. These counts cover more than the `slots` of `kpi.jsonl`, so the two are not joined.
Each count of a sample has `interface` beside `typed`: a result, a parameter, or an instance variable whose type holds an interface of the methods it needs, and a call on such a value. A sample counts `void` results among `typed` and also under `void`.
The page has one share, the places that are not `untyped`, so every number of that section rises toward the goal of 100%. A class, an interface, and `void` say different things, so the page names each count beside the share.

The detailed charts open with type slots and false findings. The page opens with the project goals and the two verification coverage measures above.
A run whose commit holds a merged change whose soundness or run-time review issue is still open is preliminary. The pages workflow asks `bin/review-pending --json --all` when it builds the page, since a review that ends later makes the run official, and stops when it cannot read the list, so the published page stays. The page leads with the newest official value and shows a preliminary one beside it, with the number of changes it awaits, dashed and hollow in the charts.
Each chart has a table with the last value of each target and its change over a day. Hover a run to see each target's value there.
A failed run is not drawn: a line goes on from the run before, a value from an earlier run says its time, and the folded health table lists the last twenty runs. Once a detailed report expires, its chart link points to the corresponding line in `kpi.jsonl`.
A number that a run does not have shows its reason, never a zero. Every other number of this document stays in `kpi.jsonl` and in each run's document.
The same workflow writes the README badges from the last run that did not fail: the share of methods with a type and the false findings. The Lean theorems come from the latest run, since a run that failed on an app still counts them. `badge-rename.json` is still written for links to it.

The daily metrics workflow, which published the page before, is gone. Its Lean counts are the `trust` group, and it built the Lean models every day, which the pipeline of each Targets run does as well.

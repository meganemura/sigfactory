# Opportunity analysis

These scripts answer one question about an app: which rule or contract would type the most slots next, and what else would it need?
They change no decision of sigfactory and ship in no gem. Every number they give is an estimate or a ceiling, never a published result.

- `record.rb` runs `sigfactory rbs` in an app and keeps what each round asked and answered.
- `graph.rb` turns the last round into a graph: each untyped slot with **every** thing it waits for, where the engine names only the first. The needs of a slot are joined by "and". The graph does not know an "or", such as two ways to type one call.
- `closure.rb` gives the slots that a set of closed gaps would type, as a least fixpoint. Slots that wait only for each other stay untyped.
- `rank.rb` ranks the gaps over several apps, sorts the untyped slots by who can free them, and finds the pairs that give more together than alone.
- `grant.rb` measures a ceiling: it takes one refusal away, or puts one declaration in, and lets the real checker and the real rounds run.
- `compare.rb` compares two runs, or the four runs of two changes, by their slots.
- `useful.rb` counts what a run gives the author of the app: calls whose receiver has a type, and arguments that have one, per folder.
- `receivers.rb` counts those calls by the place where the type of the receiver is first lost.
- `waiting.rb` lists, for each such call, every gap between it and an exact type.
- `ordinary.rb` and `evidence.rb` are kept as the record of an experiment that was refused: guards replaced by assumptions, and types guessed from names ([record](../../docs/research/2026-12/22-ordinary-ruby.md)). Do not use them to choose a type.

## Three kinds of number

| Kind | Where it comes from | What it may be used for |
| --- | --- | --- |
| Estimate | `rank.rb` on a graph | choosing what to try |
| Ceiling | `grant.rb`, with a safety condition removed or a type nobody proved | deciding if a rule is worth its proof |
| Measured | `record.rb` with switches that exist | the effect of a rule |

The denominator is the slots the rounds decide: method results, instance variables, and private parameters. It is not the denominator of the published yardstick.

## One run

From a copy of an app whose bundle holds sigfactory and scarp:

```sh
tools=<checkout>/verification/opportunity
SIGFACTORY_CHECKER=scarp bundle exec ruby $tools/record.rb app.rec rbs
bundle exec scarp check --format=json --calls --results --with-fixes > app.checker.json
bundle exec ruby $tools/graph.rb app.rec app.checker.json app.json
ruby $tools/rank.rb app.json other.json
```

The app needs `Sigfactory.types_from_bodies = true` in `config/sigfactory.rb`.
Set `SCARP_RBS_DIR` to the rbs gem's folder, as for scarp. Without it, the graph cannot tell a library method that gives its block's value from one that says `untyped`.
A run keeps its decisions in `.sigfactory/results.json`. Remove the file before a run, or no round is recorded.

For a ceiling, run the same command with `grant.rb` in place of `record.rb` and set `OPPORTUNITY_GRANT`, `OPPORTUNITY_TYPES`, `OPPORTUNITY_SLOTS`, or `OPPORTUNITY_NIL`. The head of `grant.rb` lists them.

## Limits

- A call behind an untyped receiver has an unknown result. The upper bound takes it as typed, the lower bound as untyped. On the apps measured so far, the truth was near the lower bound.
- A slot may have a further reason that the rounds reach only after the first is gone. So a prediction is too high more often than too low.
- A declaration in `OPPORTUNITY_TYPES` replaces only the declaration of that owner. Where a controller has a `render` of its own, a type for the library's `render` changes nothing. Read the written signature first.
- A type that no signature declares makes the rounds go back and forth until the limit of 12. Name such a class in `OPPORTUNITY_SHELLS`.

`ruby verification/opportunity/opportunity_test.rb` runs the tests, in sigfactory's bundle.

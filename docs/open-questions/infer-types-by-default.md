# When may `Sigfactory.infer_types` be on for every application?

## What is unsure

With `Sigfactory.infer_types = true`, sigfactory types results, instance variables, and parameters from the application's own code. [The goals](../goals.md) ask for a type in every place, and also that no type written is wrong and no line of the check false.
It is a setting only because the last two are not yet shown to hold with it. The setting goes away with the default.

## What the code does now

It is off unless `config/sigfactory.rb` turns it on (`Facts#infer_types`).

## Size

Measured with scarp at 703a82790 with the changes this file came with, inference off and on, with the shelf left out. A line that only inference brings may be a true fault: these are counts and not verdicts.

| | lines off | lines on | `sigfactory rbs` off | on |
|---|---|---|---|---|
| CodeTriage | 71 | 75 | 37 s | 67 s |
| Writebook | 23 | 40 | 40 s | 84 s |
| Campfire | 101 | 132 | 82 s | 149 s |
| Lobsters | 182 | 188 | 87 s | 198 s |

The times are from a machine that ran other work beside them.

## What would settle it

Each of these, on one commit of main:

1. No wrong type is known with inference on, rare forms of Ruby included. A form that keeps bringing wrong types goes back to `untyped`. Known today: an `inject` or a `reduce` with no element, and a send of a name that the text gives only in part.
2. Every case file under `test/probes/` and the replays of older counterexamples pass in one run, with Steep and with scarp.
3. No line of the check on the target applications is false because of inference. Each line that only inference brings is read by a person or an agent and is a fault of the code or a gap in what it states.
4. The types hold while the test suites of the target applications run.
5. A first `sigfactory rbs` and a check after an edit stay within a time a person waits for, measured on Lobsters, the largest target.

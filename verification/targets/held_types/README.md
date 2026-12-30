# Do the written types hold when the app runs?

This counts, over every place that `sigfactory stats` counts, whether the values of a run are of the type written there.
A place is one method result, one parameter, or one instance variable of the app's own code.
It checks the types and never makes one: a value that was seen says nothing of the ones that were not.

| Count | Meaning |
|---|---|
| held | values came, and each was of the type |
| partly | each was, as far as it could be asked: `untyped` inside, an empty list, a class that only RBS has |
| broke | a real value was not of the type |
| fake | only objects that the tests make for themselves (mocks, classes defined under `test/`) were not |
| open | nothing came but what settles nothing: a nil that may be the parameter's default, a call left by a raise |
| unreached | no value came, so nothing is known |

An unreached place is never counted as right.
Types that sigfactory derived and types written by hand, under `sig/hand`, are counted apart, and so are classes, interfaces, `void`, and `untyped`.
For an interface, a value has to answer each of its methods.
The rows named `beside` are defs that `stats` does not count, such as the ones in a concern's `class_methods` block.
The last line counts unions with a member that no value was of. Such a type may be too wide, or the tests may not try that case, so it is no error.

What it does not see: the elements of a generic object other than an Array, a Hash, a Set, or a Range, nor those of a class that inherits from one of these with elements of a named type; the default of a Hash; the values a block is given; the second of two parameters with one name; the argument of a writer that Ruby makes; and the instance variables of a class itself.
Ruby shows no trace a call of a reader it made, so the variable answers for it, at each call and return of a method of the object. An object seen with the variable unset, once its `initialize` came back or while another method runs, makes such a reader `partly` at the best; one that nobody calls but by the reader is not seen, and neither is an alias of a reader, or a def that takes the reader's place later in the run. A reader that comes after the first object of its class was seen has no count of its own.
A variable is read when a method of its object is called and when it comes back. A value that was written and replaced with no such call or return in between is not seen, and neither is the nil that a read of an unset variable gives: `held` for a variable speaks of the values it was found with. The last line of the report counts the variables without nil in their type that some object had not set.
A parameter is read behind the defaults of the parameters after it, which may have changed what it holds.
A collection of more than 500 elements is sampled, so it is `partly` at the best.
A nil from a def that may come back by a `return` in a block, a `rescue`, an `ensure`, or a `for` of its own, or out of a `begin` that has both, is `open`: where a method written in C made the call, as `map(&:title)` does, Ruby tells a trace nil for whatever the def gave. So a wrong nil of such a def is no finding, and a `return` in a string of code is not seen.
A nil from a def that a raise left is `open`, and `bot` is held only where the raise was rescued outside the def.
Such a nil that no rescue explains, or one that may be the default of a parameter, makes the place `partly` at the best.
Where a call may have taken one of several overloads, because of its block, the number of its arguments, or values that fit more than one, a result has to be of each of them, else it is `partly` too.
A Ractor is not watched. What a signal's trap raises while a value is asked `respond_to?` is lost. A method that ends with its thread, or that a caller leaves by `throw`, or by `break` or `return` in the caller's block, looks as if it gave nil, so read such a finding by hand. So does, now and then, one that a timeout ends: Ruby traces no raise that comes in the last instant of the watcher's own work, and what it left counts as `open` only where a `rescue` takes it before the next call.
A worker process that is killed leaves no tally, and the report says how many did, so run a suite that forks workers in one process.

## Columns and associations

Rails writes the readers of columns and associations while the app runs, so `sigfactory stats` counts none of them, and the report has a table of their own for them. The names come from the booted app's facts.
A place there is one type written for one reader. A column that no row holds yet may be nil, so a model can have two types for a reader: one for a `saved` record and one for a `new` one, in its `_Unsaved` interface. Each value is held to the type of the record it came from, and to the reader of each model above it. A reader with one type is held to that by `any record`.
The type of a saved record speaks of what the database holds. A nil that code assigned and no row holds is `assigned`, and any other value that is not of the type is `broke`.
Only the body that answers the call counts: a reader that the app defines again is a place of the table above.
A nil is `open` where something was raised while the reader ran.
A collection's class is asked and its records are not. A collection of a class that only the signatures have is `partly` at the best.
It does not see what comes by another way than the reader, as `record[:note]`, `pluck`, or a query's value, nor the other methods that Rails makes for a column, as `note_was`.

## Values in templates

A template declares no type, so `sigfactory stats` counts nothing in one. What a finding in a template stands on is the type that the checker reads for each expression there, and the report has a third table for these: each call, each read of a local or an instance variable, and each constant that is no class, in every template that the app's facts hold.
`template_places.rb` asks for those types as `sigfactory check` does, and adds them to the plan with each template's Ruby marked around the same expressions. While the tests run, the handler of such a template gives the marked Ruby, so each value is held to its type at the place and the moment it is used. The template files stay as they are.
A value with a type that holds `untyped` somewhere is `partial` and is held as far as it can be asked. One with no type is `reached` at the best.

It does not see a literal, the parameter of a block where it is bound (each read of it counts), an attribute write, a pattern, a template outside the facts, an expression that the checker gives no type for (`template_places.rb` prints how many), or a fragment that came from a cache. The first line of the report counts each compiled template whose Ruby is another one than the plan read.

## Reading what broke

Read every `broke` row by hand before calling a type wrong. Four kinds are not errors:

- A test handed the code an object of a library's class, such as an OpenStruct, in place of the real one. The watcher takes it for a real value.
- A variable held the value only between two statements, as the nil in `@order = Order.first` ahead of `@order ||= Order.new(given)`. sigfactory leaves that nil out only where no code reads it there: with a read in `given`, or in a `rescue_from` for what it raises, the type keeps the nil.
- A test stubbed a method that the def calls last, and the stub gave another value, as the nil that Mocha's `expects` gives in place of a job.
- An object answers a method of an interface through `method_missing` and does not say so to `respond_to?`, as an attachment proxy of Active Storage with nothing attached.

## Running it

Run an approved app only, on a copy, in the isolation that [the approved apps](../APPROVED_APPS.md) ask for.
In the copy, after `sigfactory rbs`:

```console
$ bundle exec ruby verification/targets/held_types/plan.rb APP plan.json
$ bundle exec ruby verification/targets/held_types/template_places.rb plan.json   # in APP, for the values in templates
$ HELD_PLAN=plan.json HELD_OUT=/tmp/tally bundle exec ruby -r./verification/targets/held_types/watch.rb bin/rails test
$ ruby verification/targets/held_types/report.rb plan.json /tmp/tally --places places.tsv
```

Give each run a new `HELD_OUT`, since the report adds up every tally of that name. A process that ends with `exit!` writes none, and the report says how many did.
`report.rb` prints totals alone. `places.tsv` names code, so for a real app it stays private.

To see that the watcher finds wrong types, write the plan with `HELD_SPOIL=1`, which puts a wrong type at every place, and run the tests again: each place that a value settles has to count as `broke`.
`held_types_test.rb` does the same with single wrong types in an invented class.

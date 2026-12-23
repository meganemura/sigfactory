# Enqueued jobs

What a call that hands a job to its queue gives: `ImportJob.perform_later(import)` as a method's last line.

## What the gem ships

- `perform_later` on a job class gives `instance | false`: the job, an object of the class the call names, or `false`.
- `enqueue` on a job gives `self | false`.
- `set` on a job class gives an `ActiveJob::ConfiguredJob`, whose `perform_later` gives `ActiveJob::Base | false`. A configured job keeps the class it was made for in a variable, so the type names the class of every job.

`false` is no rare case: a `before_enqueue` callback that halts and an adapter that raises `ActiveJob::EnqueueError` both give it.
The arguments stay `untyped`.
Each type is closed over the methods its body calls (`closed: true`): where a job class answers `enqueue` or `job_or_instantiate` with a def of its own, the type is withheld with the place.
It also asks that Ruby's own `new` makes each job (`makes:`): where a job class or a module of the app's answers `new`, `perform_later` would hand over whatever that gives, so no job class gets the type.
An argument that says it is a job of the class is taken for one, so a file of the app that defines `is_a?` on any class takes the types of both `perform_later` away (`kept_names:`).

## What it stands on

- The marker lines of `stands_on` in the locked Active Job. `enqueue` ends in a test of the job's own mark: `self` where it is set, `false` where it is not. What the callbacks, the adapter, and `raw_enqueue` give is dropped, so the transaction hook that Active Record adds in front of `raw_enqueue` changes when the job is handed over and not the value.
- `job_or_instantiate` gives its first argument where that is a job of the class, and `new` otherwise.
- `enqueued_jobs_conformance.rb` runs on the bundle's own Active Job with an adapter that gives a Symbol: a job it takes, one it refuses, one a callback halts, one held for a commit, and one handed over whole, by each of the three calls.

## What it assumes

- No code of the app makes an `ActiveJob::ConfiguredJob` for a class that is no job.

## What Lean proves

`EnqueuedJobs.lean` models how the enqueue of a job ends: taken, refused, halted, or held.

- `gives_the_type`: every ending gives the job or false.
- `agrees_sound`: the checker that `certify` asks about one run holds each value the conformance saw to the model's.

# Performed jobs

What a job that runs at once gives, `ImportJob.perform_now(import)`, and the queue that `queue_as` names.

| how the job ends | what `perform_now` gives |
| --- | --- |
| `perform` gives a value | that value |
| a `before_perform` callback throws `:abort` | `false` |
| an error that `rescue_from`, `retry_on`, or `discard_on` takes | the error object, not what the handler gives |
| an error with a cause that one of them takes, where none takes the error | the cause |
| any other error | it raises |

- `queue_as :mail` and `queue_as "mail"` name one queue. `queue_as { ... }` keeps the block, which runs with the job as self, once for each job, at the first read of `queue_name`.
- `nil` stands for the default name, and `queue_name_prefix` goes in front of the name. `queue_as :mail` puts it there when that line runs, and a block when the name is first read.

What `perform_later` gives is the contract [enqueued_jobs](../enqueued_jobs/README.md).

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it.
The result of `perform_now` is not the type of `perform` alone: a callback adds `false`, and a handler adds an error of its class, so `perform_now` stays `untyped`.

## What it stands on

- The marker lines of `stands_on` in Active Job, and `rescue_with_handler` of Active Support, which gives the error that a handler took.
- `performed_jobs_conformance.rb` runs jobs of its own on the bundle's Active Job, one for each ending of the table, and reads the queue of ten job classes, with a prefix and without.

## What Lean proves

- `gives_a_value_of_perform`: the call gives a value of `perform` exactly where the job ended with it.
- `the_default_written_out`: no name and the default name send a job to one queue.
- `performs_sound` and `queues_sound`: the checkers that `certify` asks about one run hold what it saw to the model's.

## What it assumes

- The model speaks of a job with one ending of the table: a `before_perform` that halts, an error that one handler takes, itself or by its cause, and does not raise again, an attempt of `retry_on` that is not the last, or none of these. Of any other option, state, adapter, or type of value it says nothing.
- The prefix and the default name are set before `queue_as` runs, and stay. A prefix that is set behind `queue_as :mail` is not in the name; behind a block it is, which the conformance holds.
- The job class defines none of these methods for itself, and has no `around_perform` callback. A handler that raises again raises through the call, and so does the last attempt of a `retry_on` with no block; the conformance holds both.

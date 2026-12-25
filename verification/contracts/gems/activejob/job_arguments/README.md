# Job arguments

A job is run by its class: `PackJob.perform_later(order)`, `perform_now`,
the same after `set`, or `PackJob.new(order)` and then `enqueue`. Each
makes one job that holds the list of arguments, and `perform` gets that
list. A job that waits is written down and made anew, element by element,
with the keywords as keywords.

The gem reads such a call as a call of `perform` (`Performed`), only where
Reflect says that each method on the way is Active Job's own, or one in
front of it that hands on what it was given, that the app registers no
Global ID locator, and that every serializer is Active Job's own. What a
plain value or a record comes back as is the contract on delivered
arguments' to say (`actionmailer/delivered_arguments`). A type with a class
that is not on that list leaves the parameter untyped.

A block of `around_perform` runs before `perform` reads the arguments, so
what it writes into them is what `perform` gets. The gem follows one shape
of such a block, which puts the record in the place of its id
(`JobRecords`), only where Reflect finds the block among the job's callbacks
with no condition (`runs_around`). Any other write leaves the argument
untyped.

## What it assumes

- A job that waits in the queue was put there by the code as it is now.
  One that an earlier version enqueued, or one written by hand, may hold
  other arguments.
- A library runs a job of the app only through Active Job, with the
  arguments that the app gave. A job whose class the app hands to other
  code, or names in a file such as a schedule, gets no type.
- The same for an action of a mailer whose class the app keeps to itself.

## What Lean proves

`JobArguments.lean` models the way through the queue over trees of lists
and hashes, for any set of plain values.

- `through_queue`: what comes back has the places, the keys, and the
  keywords of what went in.
- `typed_comes_back`: where each plain class has a type for what the queue
  gives back, `Array[T]` of it holds the list that comes back.
- `a_retry_keeps_the_type`: a job enqueued again keeps the type.
- `agrees_sound`: the checker that `certify` asks holds each way that the
  conformance ran to the model.

# Later deliveries

What `OrderMailer.receipt(order).deliver_later` gives, as a method's last line.

## What the gem ships

- `deliver_later` and `deliver_later!` on a message delivery give `ActiveJob::Base | false`: the job that will deliver the message, or `false`.

The type names the class of every job, since each mailer may set a job class of its own.
`false` is no rare case: a `before_enqueue` callback that halts and an adapter that raises `ActiveJob::EnqueueError` both give it.
Each type is closed over the methods on the way to the queue (`closed: true`), and asks that Ruby's own `new` makes each job (`makes:`).

## What it stands on

- The marker lines of `stands_on` in the locked Action Mailer and Active Job. A delivery whose message was read raises. Any other one ends with `perform_later` of the job class that the mailer names, and that ends with `enqueue`: the job where it is marked as enqueued, and `false` where it is not.
- Each mailer of the booted application has a class of Active Job as its `delivery_job`, and no file of the application but its configuration names `delivery_job` (`mail_delivery_jobs` of `Reflect::EXPANSIONS`).
- `later_deliveries_conformance.rb` hands deliveries to an adapter that gives a Symbol: one it takes, one it refuses, one a callback halts, one of a mailer with a job class of its own, and one with params.

## What Lean proves

`LaterDeliveries.lean` models how the enqueue of the delivery's job ends: taken, refused, halted, or held.

- `gives_the_type`: every call that returns gives the job or false.
- `agrees_sound`: the checker that `certify` asks about one run holds each value the conformance saw to the model's.

# `void` for what Rails runs of a job, a channel, and a connection

The rule writes `void` for `perform`, for the public methods of a channel, and for `connect`, where no text reads what they give (`lib/sigfactory/void_results.rb`).
No value gains a type, so a mistake refuses nothing by itself: the statement "nobody reads it" is false.

`pure_forms.rb` asks the class about 26 forms, and `shop_forms.rb` 25 classes in one booted copy of the shop.
Both ran on 3b2c5bd99, and the shop with Steep and scarp, with the same result. `sigfactory check` refused nothing in it.

## Right

- `assignments.rb`, with `assignments.rbs`: an assignment (`self.name = 1`) gave its right side to Ruby, to Steep, and to scarp in 28 ways of writing it: as an argument, in a list, in a multiple write, in a `for`, after `rescue =>`, with `&.`, with `[]=`, and in a lambda.
- A direct call on a typed channel, job, or connection, `super` below, and `send(:name=)` kept the method untyped.

## The value is read and the method is void

| Read | In the shop |
| --- | --- |
| `OptJob.set(queue: :low).perform_now(1).to_s` | void |
| `job.perform_now.to_s` and `kind.perform_now(1).to_s`, where the checker has no type for the receiver | void |
| `set_callback(:perform, :around) { \|_, block\| say(block.call) }` | void |
| `ActiveJob::Base.around_perform { ... }`, or `kind.around_perform { ... }`, in another class's text | asked alone: void |
| `set_callback(:execute, :around)`, and a module with a `perform_now` of its own prepended in another module's text | asked alone: void |
| `subscriptions.execute_command(data)`, `connection.handle_channel_command(data)`, and a connection's `around_command` that keeps `yield` | asked alone: void |

Rails 8.1 hands the value on for `set`, both `around` callbacks, `execute`, `execute_command`, and `around_command` (run in a runner).

Two causes:

- An unknown receiver of `perform_now` is left out, as it is for an action. The names of actions are names that most objects answer; `perform_now` is Active Job's alone, so each read of it on a receiver that is no job of another class should count for every job.
- The list of the places that hand the value on is short of `set_callback` with `:perform` or `:execute`, of a callback macro on another receiver than self, and of the connection's command methods. Asking by the word is enough: a text that names one of them beside a job or a channel is rare.

## A gem that reads the value

GoodJob 4.24.3 keeps what `ActiveJob::Base.execute` gives, in `GoodJob::Job#perform`, and asks it whether it is an exception.
So a `perform` that returns an exception is a failed job there. Solid Queue, Sidekiq, Resque, and Delayed Job drop the value.

# Does `void` on an action, a callback, or a migration need the body of Rails that drops the value as a checked premise?

## What is unsure

`-> void` says that no call by name reads what a method gives.
For an action, a callback, a job's `perform`, a channel's action, and a migration's `change`, that rests on Rails: `ActionController` runs an action as a statement, and `ActiveRecord::Migration#exec_migration` runs `change` as one.
`ActiveJob::Base.execute` and `ActionCable::Channel::Base#perform_action` do give the value on, to the adapter of the queue and to the connection, which drop it.
A gem may put a body of its own in front, as one that prepends to `exec_migration` and keeps what `super` gives.
A shipped contract states such a premise as a digest of the body, and stops standing where the app holds another one.

## What the code does now

The app's own overrides are read: `VoidResults#passed?` (`lib/sigfactory/void_results.rb`) keeps the method untyped unless each one hands on with `super` and drops the value.
What a gem puts there is not asked, and no digest of Rails' bodies is checked.
Nothing false follows for a caller: `void` holds every value, no checker gives it a class, and a gem's code is not checked.

## Size

At 2026-12-23, `void` stands on Rails for 307 migration methods on Writebook, Lobsters, and CodeTriage (17, 203, and 87).
GoodJob 4.24.3 is a gem that reads what a job gives: it takes the value of `ActiveJob::Base.execute` and asks whether it is an exception. Solid Queue, Sidekiq, Resque, and Delayed Job drop it.
No gem of these applications was seen to read what an action or a migration gives; that was not searched for.

## What would settle it

A gem that reads the value of an action or a migration.
Then `process_action`, `send_action`, `exec_migration`, and `run_callbacks` become reviewed bodies of a contract, and `void` stands on that contract.

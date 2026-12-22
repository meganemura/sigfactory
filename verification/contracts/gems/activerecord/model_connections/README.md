# Model connections

The connection of an Active Record class: `Order.connection.execute(sql)`, `ActiveRecord::Base.lease_connection`.

## What the gem ships

`connection` and `lease_connection` give an object of the adapter class that the app's databases name, such as `ActiveRecord::ConnectionAdapters::SQLite3Adapter`.

`with_connection` stays untyped, since it gives what its block gives.

## Where it stays untyped

The booted app reads the adapter class of each database configuration of every environment, and of each pool it opened.
Both methods keep the skeleton's type where these are not one class, as in an app that runs its tests on SQLite and its production on PostgreSQL.
The same holds where the app's code opens a connection to anything but a configuration by its name, as `establish_connection(ENV["LEGACY_URL"])` does.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record: the pool that a class finds, the lease of a thread, the checkout, and the connection a pool makes from its configuration.
- The query cache's module is ahead of the pool. Its `checkout_and_verify` gives the connection it was handed, whatever the pool's own gives.
- `model_connections_conformance.rb` asks for the connection each way, on a database of its own in memory.

`connection` is nil in one case, which the contract assumes away: code that releases the connection inside a nested `with_connection(prevent_permanent_checkout: true)` and then asks for it in the same block.

## What Lean proves

`ModelConnections.lean` models a thread's lease: whether it holds a connection, and the mark that says how it was asked for.

- `marked_is_held`: after any leases and releases, a lease with a mark holds a connection.
- `connection_is_held`: so `connection` gives one.
- `agrees`, which `certify` asks about, runs the ways of asking that the conformance ran.

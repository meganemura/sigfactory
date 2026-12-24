# Model connections

The connection of an Active Record class: `Order.connection.execute(sql)`, `ActiveRecord::Base.lease_connection`.

## What the gem ships

`connection` and `lease_connection` give an object of the adapter class that the app's databases name, such as `ActiveRecord::ConnectionAdapters::SQLite3Adapter`.

`with_connection` stays untyped, since it gives what its block gives.

## Where it stays untyped

The booted app reads the adapter class of each database configuration of every environment, and of each pool it opened.
Both methods keep the skeleton's type where these are not one class, as in an app that runs its tests on SQLite and its production on PostgreSQL.
Agreement is not enough: a process of another environment takes `DATABASE_URL` ahead of the file, and the app's code can open a connection to another database once it runs. So both types also need that no other adapter can be reached at all:

- Active Record finds an adapter's class by its name in a table (`ConnectionAdapters.resolve`), and the file of each of its own first asks Bundler for the driver's gem. So the app's lock has to hold the driver of this adapter alone.
- The table names no class but Active Record's own and this one, and no file of the app and no gem built on Active Record adds to it. A gem that ships an adapter names Active Record among its dependencies: that is taken for granted.
- Active Record builds each configuration from a name, a URL, or a Hash itself, but it takes an Array of configurations as it is, and the list it holds can be added to. So the app's code gives other configurations only as a Hash, or gives those from before back.

A method of the pool is one that the app's code may define again on the one object it asks, as `def pool.lease_connection` does.
Such a definition anywhere in the app's code keeps both methods untyped, and so does a `new` of the app's own on the adapter class.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record: the pool that a class finds, the lease of a thread, the checkout, and the connection a pool makes from its configuration.
- The query cache's module is ahead of the pool. Its `checkout_and_verify` gives the connection it was handed, whatever the pool's own gives.
- `model_connections_conformance.rb` asks for the connection each way, on a database of its own in memory.

`connection` is nil in one case: code that releases the connection inside a nested `with_connection(prevent_permanent_checkout: true)` and then asks for it in the same block.
So both methods keep the skeleton's type where a file of the app writes that keyword.

## What Lean proves

`ModelConnections.lean` models a thread's lease: whether it holds a connection, and the mark that says how it was asked for.

- `marked_is_held`: after any leases and releases, a lease with a mark holds a connection.
- `connection_is_held`: so `connection` gives one.
- `agrees`, which `certify` asks about, runs the ways of asking that the conformance ran.

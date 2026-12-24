# Rejected connections

`reject_unauthorized_connection`, which a connection of Action Cable calls where it finds no user.

## What the gem ships

The method gives `bot` (`gives`): it writes to the log and raises. So `find_session || reject_unauthorized_connection` has the type of the session, with no nil.

## What it stands on

- The marker line of `stands_on` in the locked Action Cable.
- `rejected_connections_conformance.rb` calls the method on an object of its own, with a logger that writes and with one that fails.

A text of the application that defines a method named `raise` takes the type away.

## What Lean proves

`RejectedConnections.lean` models a body as statements one after another.

- `a_raise_never_returns`: a body that reaches a raise never returns, whatever comes before it.
- `agrees_sound`: the checker that `certify` asks about takes a run only where no call returned.

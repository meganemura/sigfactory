# Callback runs

What the callbacks of a model around a create, an update, and a destroy run on, in which order, and what stops the write.

| the write | in front of it | in its transaction | after the commit |
| --- | --- | --- | --- |
| `create` | `before_validation`, `before_save`, `before_create` | `after_create`, `after_save` | `after_create_commit` |
| `update` | `before_validation`, `before_save`, `before_update` | `after_update`, `after_save` | `after_update_commit` |
| `destroy` | `before_destroy` | `after_destroy` | `after_destroy_commit` |

- A name is sent to the record, and a block runs with the record as self, with a parameter or without.
- What a callback gives is dropped: `false` stops nothing.
- `throw :abort` in front of the write stops all that follows, and `save` and `destroy` give `false`.
- Behind the write nothing catches `throw :abort`, so it raises `UncaughtThrowError`. In the transaction the row goes with it; after the commit the row stays.
- A `_commit` callback inside an open transaction waits for the outer commit, and does not run where that rolls back. There one record has one commit for all of its writes: a record that was created and then updated runs `after_create_commit` alone, and one that was created and then destroyed `after_destroy_commit` alone.
- One name given to both `after_create_commit` and `after_update_commit` runs for the last of the two alone, since the second line takes the place of the first in the chain of the commit.

The blocks of `after_create` and `after_destroy` have their self typed by [record_callbacks](../record_callbacks/README.md).
The checks between `before_validation` and `before_save` are in [custom_validations](../../activemodel/custom_validations/README.md).

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it.
Self in the blocks of the other callbacks stays what the signatures of the app's bundle say.

## What it stands on

- The marker lines of `stands_on`: a chain sends a name to its target and runs a block with `instance_exec` on it; a write runs inside its chain; and the three `_commit` methods register one condition each on the kind of the write.
- `define_model_callbacks` skips the after callbacks of a chain that was ended.
- `callback_runs_conformance.rb` runs each callback in its three forms, and then each write with nothing in the way, with each callback giving `false`, and with each one throwing `:abort`, on a table of its own in memory.

## What Lean proves

- `false_stops_nothing`: whatever values the callbacks give, a write runs the same ones and ends the same way.
- `false_means_not_written`: where the call gives `false`, the row was not written.
- `a_commit_callback_follows_its_own_commit`: a `_commit` callback runs only where the row was written for good, and only for its own kind of write.
- `runs_on_the_record` and `agrees_sound`: the checkers that `certify` asks about one run hold what it saw to the model's.

## What it assumes

- The model speaks of `save`, `update`, and `destroy` of one record that is valid, on SQLite. Of any other option, state, adapter, or type of value it says nothing.
- The model has one write of a record, in a transaction of its own. The conformance holds what the `_commit` callbacks do in an open transaction, with one write and with two.
- No write stands in a savepoint. A record that is created in a transaction and destroyed in a savepoint of it that rolls back runs `after_destroy_commit` at the outer commit, though its row is there; the conformance holds that.
- Each callback is given with no `if:`, `unless:`, or `on:`, and one stands on each hook.
- The model keeps the registration methods of Active Record, and no gem puts a callback of its own on the chains. The callbacks that associations add, such as the ones of `dependent:`, run on the same chains and are not in the model.

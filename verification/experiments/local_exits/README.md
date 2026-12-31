# A local at the end of a statement sequence

A write in the same branch as a final local read can establish the
local's type on paths reaching that read. An earlier exit may still
supply a different method result. For example, if a call raises before
the write, a rescue that reads the local can see its initial nil.

Exits.lean models one finite execution path at a time. The sequence
ends by reading the local. Each step either assigns it, preserves it,
returns from the method or raises into a handler. The handler sees the
local at the raise and either supplies a value or propagates an exception.
An ensure runs last. Normal completion preserves the pending outcome,
even when cleanup rebinds the local. A return or raise in cleanup
replaces that outcome.

* exact_need characterizes the predicate required for all successful
  results of the body and handler.
* dominates splits a path at a direct write. Before it, only premature
  exits need checking. After it, check the suffix with the written value.
  The write must actually occur on every path that falls through the
  prefix. An assignment inside a skipped branch cannot justify a read
  outside that branch.
* exact_exit characterizes the final result including cleanup.

A program analysis must account for all possible paths and effects,
including captured locals. The model treats values as references and
does not track mutations to their contents. Exceptions carry no
successful value. No inference about termination follows.

## Replay

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/local_exits/Exits.lean)
    bundle exec ruby verification/experiments/local_exits/replay.rb

The Ruby replay checks 625 four-step plans with three initial locals,
three handler choices and three cleanup choices. Its prediction selects
the first exit and searches backwards for the last completed assignment.
It also distinguishes exceptions from the body and from cleanup.

Of 16,875 executions, 5,625 return the cleanup string and 5,625 raise
the cleanup exception. With normal cleanup, results include 1,509 hashes,
693 integers, 2,448 false values and 159 nils. The remaining 816 propagate
the body exception.

# Traveled time

What `travel_to`, `travel`, and `freeze_time` do to the clock of a test, and what they give.

| the call | with a block | without a block |
| --- | --- | --- |
| `travel_to(time)` | the clock stands at `time` for the block | it stands there until `travel_back` |
| `travel(2.days)` | the same, two days from what the clock shows | the same |
| `freeze_time` | the same, at what the clock shows | the same |

- With a block the call gives the block's value, and the clock is where it was before: the real time, or the time of an earlier call. An error in the block sets it back too. The part of a second that an earlier call kept with `with_usec: true` is lost there.
- Without a block the call gives `nil`, and the end of the test sets the clock back.
- Self in the block is the test.
- One of the three with a block inside the block of another raises. One without a block is taken.
- `Time.now`, `Time.new` with no argument, `Date.today`, and `DateTime.now` show the time, with the part of a second dropped. Under `with_usec: true` the first two keep it, and `DateTime.now` still has none.

## What it writes

Only `travel_to` gets a shipped type. Its final conditional gives nil or the
value of a zero-argument yield. The ensure clause discards its own result.
The optional result includes nil even when a supplied block is skipped.
The two wrappers delegate to a potentially replaced method and keep their existing types.

## What it stands on

- The marker lines of `stands_on`: `travel` and `freeze_time` hand their block to `travel_to`, which stubs the four methods, yields, and in an `ensure` sets the clock back.
- `traveled_time_conformance.rb` makes each call from the real time, from a moved clock, and inside the block of an earlier call, and reads the clock inside the block and after the call.

## What Lean proves

- `a_block_leaves_the_clock`: after a call with a block the clock is where it was, for every distance.
- `gives_the_blocks_value`: the call gives the block's value exactly where the block ran.
- `freeze_is_travel_by_nothing` and `travel_adds_up`.
- `agrees_sound`: the checker that `certify` asks about one run holds each row to the model's.

## What it assumes

- The model speaks of one call after another on one thread. Of any other option, state, adapter, or type of value it says nothing.
- `travel_back` is given no block. With one, it runs the block at the real time, gives its value, and puts a clock that was moved back to where it stood, without a part of a second, also inside the block of another call, which the conformance holds.
- Times are whole seconds: the model counts days, and has no part of a second.
- Nothing else stubs these four methods, and the test class defines none of the helpers for itself.

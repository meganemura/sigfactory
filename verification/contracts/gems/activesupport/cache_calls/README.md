# Cache calls

What the calls of `Rails.cache` give, on the memory store and on the null store, outside the local cache of a request.

| the call | the memory store | the null store |
| --- | --- | --- |
| `read` | the value, or `nil` | `nil` |
| `fetch` with a block | the value that is there, else the block's, which it keeps | the block's value, each time |
| `write` | `true`; `false` under `unless_exist: true` where a value is there | `true`, though it keeps nothing |
| `exist?` | `true` or `false` | `false` |
| `delete` | whether an entry was there | `false` |

- A `nil` that was written is kept: `exist?` gives `true`, and `fetch` gives `nil` and does not run its block. With `skip_nil: true`, `fetch` does not keep the `nil` of its block.
- An entry that has run out is not there for `read`, `fetch`, and `exist?`. `delete` still gives `true` for it, until a `read` or a `fetch` has dropped it.
- `read` gives a copy, so a change of it leaves the store alone.

The null store has a local cache, and Rails puts it around each request of an app (`Strategy::LocalCache`). Inside a request, or `with_local_cache`, the null store therefore keeps what is written until the request ends: a second `fetch` gives the first value and does not run its block, `read` gives the value, and `exist?` gives `true`.
The memory store answers the same inside and outside.

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it.
The value under a key is whatever some process wrote there, at any time, so `read` and `fetch` stay `untyped`: the block of a `fetch` says nothing of the value that is there already.

## What it stands on

- The marker lines of `stands_on` in Active Support's store, in the two stores, and in the local cache, which both stores prepend: its `delete_entry` and `write_serialized_entry` answer first and hand on what the store's own give.
- Which store answers `Rails.cache` is a setting of the app, read at run time, so the contract names it as a run-time value. Another store, such as Redis or a database, may also give `false` or `nil` for a write that failed.
- `cache_calls_conformance.rb` runs seven runs of calls on a store of each kind, and moves the clock for the entries that run out.

## What Lean proves

- `questions_give_a_boolean`: `write`, `exist?`, and `delete` give true or false on either store, whatever it holds.
- `fetch_gives_the_kept_value_or_the_blocks`, and with which of the two the block ran.
- `memory_keeps`, `read_gives_nil`, and `null_fetch_runs_the_block`, the last for every run of calls before it, outside a local cache.
- `agrees_sound`: the checker that `certify` asks about one run holds each result to the model's.

## What it assumes

- The model speaks of two keys, plain values, one time to live for the whole store, and the two stores named. Of any other option, state, adapter, or type of value it says nothing.
- The calls run outside a local cache. The model has none; the conformance holds what the null store gives inside one, and runs the memory store in both.
- No other process or thread writes between two calls, and the memory store is not full, since a full one drops older entries.
- `force:`, `race_condition_ttl:`, and `version:` are not in the model.

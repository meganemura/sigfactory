# A hash built inside a cache miss

Consider a method ending in this expression:

```ruby
@slot ||= begin
  found = {}
  rows.each { |row| (found[row.key] ||= []) << row }
  found
end
```

The result on a cache hit is the old truthy value. On a miss, a break
from the iterator still reaches the final read of found. A return from
the method bypasses both that read and the cache write. Looking only at
values written to the slot therefore misses possible method results.

Cache.lean models a finite trace after allocation. A mutation leaves the
local reference alone. A rebinding replaces it. A stop ends iteration,
and an escape returns from the method. The model records a returned
reference and an optional cache write. It assumes ordinary local and
slot access, no other writes to the slot, and no later override of the
exit. It describes successful calls and excludes raises and retries.

* preserves_identity covers mutations and iterator stops in any order.
* exact_result characterizes the result predicate on a miss, even with
  rebindings and method returns. Only actions up to the first exit matter.
* safe combines the hit and miss premises and covers every actual cache
  write using write_matches.

For an outer Hash guarantee, use a predicate on reference kinds. Contents
may change arbitrarily. Element types need separate evidence. Classify
the effects of calls as well as syntax: the replay ends with a shadowed
block parameter and a captured local changed through a closure.

## Replay

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/hash_cache/Cache.lean)
    bundle exec ruby verification/experiments/hash_cache/replay.rb

Ruby tries five actions in all length-five sequences with nil, false, an
empty hash and an integer as initial slots. A separate prediction finds
the first exit and the last preceding rebinding, then counts subsequent
insertions. Each case runs twice to check reuse or retry.

Of 12,500 first calls, 6,250 hit the cache, 3,368 write and 2,882 escape.
The 6,909 non-hash results comprise 3,125 integer hits, 902 integer
writes and all 2,882 escapes. The replay uses 7 as its only non-hash
result and guards insertions by a hash check. These synthetic counts
do not estimate application coverage.

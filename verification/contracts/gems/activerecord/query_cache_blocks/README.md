# Query cache blocks

`Order.uncached { Order.find_by(code:) }` and `Order.cache { ... }`.

## What the gem ships

`uncached` and `cache` on a model class give what the block gives (`gives`), so a block that may give nil makes the result one that may be nil.
The block is written as one that may be missing, so a method object (`&method(:one)`) and a block that the code hands on are taken, and their value stays untyped. A call with no block at all raises in Ruby and is not refused.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record. The class hands the block to its connection pool, or yields itself where it has no connection and no configuration. The pool sets the cache, yields, and sets it back in an `ensure`, whose value Ruby drops.
- `query_cache_blocks_conformance.rb` runs blocks that give an object, nil, and false on a SQLite database in memory, and one on a class with no connection.

An application that gives one of these methods, or `connection_pool`, another body takes the types away.

## What it assumes

- The pool of a model's connection is one of Active Record's own classes.

## What Lean proves

- `gives_what_the_block_gives`: for every type and value of the block, with a connection and with none.
- `agrees_sound`: the checker that `certify` asks about takes a run only where each call gave the value of its block.

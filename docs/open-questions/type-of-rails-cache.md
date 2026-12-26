# Is `Rails.cache` an `ActiveSupport::Cache::Store` in every environment of an application?

## What is unsure

The booted application shows the cache of the environment it booted in. Each environment's file configures its own, and Rails keeps any object that is no symbol and no list as it is:

```ruby
# config/environments/production.rb, which a boot in development never runs
config.cache_store = TracedCache.new
```

A cache of the application's own need not inherit from `Store`. And a true `Store` refuses code that runs: `Rails.cache.redis` answers in production, where the cache is a `RedisCacheStore`, and `Store` has no `redis`.

## What the code does now

`Rails.cache` stays `untyped`. No contract types it. `Rails.root`, `Rails.public_path`, and `Rails.env` have types, since their writers make a value of one class from whatever they are given, in every environment.

## Size

The four target applications call `Rails.cache` in 19 places of `app/` and `lib/`: CodeTriage 3, Writebook 2, Campfire 1, Lobsters 13. Most call `fetch`, which gives what its block gives and has no type either, so the type alone would give no method result a type. The tests of Writebook and Campfire write `Rails.cache =`, which takes a type of the reader away.

## What would settle it

- A reading of every `cache_store =` of the application's files that shows each value to be a symbol, a list that starts with one, or nil, since `lookup_store` makes a `Store` from those.
- A type of `fetch` that gives what its block gives, or what the cache held, so that the type of the reader has a use.
- A rule for a method that only the store of one environment has, so that the check does not refuse it.

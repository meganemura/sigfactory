# Which type may a value of `5.minutes` have, so that the check takes it where Ruby does?

## What is unsure

`5.minutes` is an `ActiveSupport::Duration`, and that type is exact. But a Duration stands in for its number, through `coerce` and `method_missing`:

```ruby
DEADLINE = 5.seconds

Process.clock_gettime(Process::CLOCK_MONOTONIC) + DEADLINE
Time.now - DEADLINE
elapsed > DEADLINE
sleep(DEADLINE)
```

Each line runs. The signatures of Ruby take a `Numeric` there, and a Duration is none, so the check refuses each one once the constant has its type.

## What the code does now

A constant that holds a Duration stays `untyped`, and so does one that holds any object whose class has a `coerce` or a `method_missing` of its own (`made_plainly?` in `lib/sigfactory/reflect.rb`).

## Size

Measured in the shop on 2026-12-23: of 34 ways to use such a constant, 19 were refused, and every one of them runs.
On Writebook one line of `app/` was refused, `monotonic_now + DEADLINE`.

## What would settle it

Signatures that take a Duration wherever Ruby or Active Support does: the arithmetic and the comparisons of `Integer`, `Float`, `Rational`, and `Time`, and the methods of Ruby that take a number of seconds.
Then `5.minutes` can have its type everywhere, not only in a constant.

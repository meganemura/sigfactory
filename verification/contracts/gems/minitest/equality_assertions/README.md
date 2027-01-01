# Equality assertions on Rails test cases

A test can compare two values of different classes. The two required
arguments have type `top`. The optional message accepts a String, a
Symbol, nil or a zero-argument callback returning a String. The conformance
checks that equality skips a deferred message and failure calls it once.
Steep can infer the wrong arity for an inline lambda from the expected
type. The check leaves those calls and calls with blocks untyped.

## What it stands on

The locked `Minitest::Assertions#assert_equal` prepares the message,
checks the expected value and passes the result of equality to `assert`.
An exception in any of those steps produces no return. The last call
returns true on a normal exit from the reviewed `assert`.

The gem writes the member on `ActiveSupport::TestCase` when Minitest
answers it. A replacement for either method can change the result.
The checks for definitions and test doubles therefore cover both names.

## What runs

The conformance exercises equality with and without a symbol message,
a failure, and a test object whose own `assert` returns another value.
The Lean model separates an interrupted comparison from the last call.
Its normal return theorem uses the original assertion. The certificate
also checks the different result when that assertion is replaced.

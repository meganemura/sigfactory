# Equality assertions on Rails test cases

A test can compare values of any two classes. Minitest also accepts any
object as its optional message. For example, it turns a Hash into text
on failure. A Proc runs only on failure. Neither conversion nor the Proc
has to succeed for the type of a normal return to hold. The three inputs
therefore have type `top`. The signature still requires two arguments
and accepts at most three. It makes no promise that a failed comparison
raises a particular exception. Calls with a block stay untyped.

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

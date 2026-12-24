# Compared digests

`ActiveSupport::SecurityUtils.secure_compare(a, b)` and `fixed_length_secure_compare(a, b)` of two Strings give true or false.

## Why it is right

- `secure_compare` is `a.bytesize == b.bytesize && fixed_length_secure_compare(a, b)`. The left side is an `==` of two Integers.
- `fixed_length_secure_compare` is OpenSSL's function of the same name, or, where OpenSSL has none, a body that ends with `res == 0`.
- `ComparedDigests.lean` models the Ruby body: `secure_compare` never raises, and gives true for equal texts alone. `compared_digests_conformance.rb` runs four pairs on the installed Active Support.

## What stays untyped

A call with a value that may be no String is refused by the type, as nil has no `bytesize`.

## What it assumes

`OpenSSL.fixed_length_secure_compare` is the one of Ruby's openssl.

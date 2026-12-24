# One of two types that each hold an untyped part

The rule: a value that is one of two records, each with an untyped part where the other has a type, keeps both types, and a key that one of them leaves untyped is untyped.

`plain_cases.rb` holds 71 ways to read such a value or to hand it on, for `bin/probe`, folds among them. No form gave a wrong type.

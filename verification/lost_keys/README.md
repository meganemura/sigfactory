# A hash whose keys the checker loses

`SIGFACTORY_LOST_KEYS=1` writes `::Hash[untyped, untyped]` for a method that only the lost keys of its hash left untyped.
A row may hold another value where the method is replaced, where a class below answers, or where the body ends early.

- `own_cases.rb`: 36 forms of one method. A target is untyped, or its type holds the value at run time.
- `beside_cases.rb`: the same projects, asked for a method that the form does not touch. Six forms take the type of this one too (an eval, an extend on a value, and four that replace `merge`), so those six say nothing of the target.
- `family_cases.rb`: 18 forms of families, callers, and methods that give nil.
- `variants_cases.rb`: the ways of `bin/probe-variants` to replace the method, without its helper that runs a block on the object, since that helper alone takes the type of the control.

Run them from a checkout of the head under test:

    bundle exec bin/probe --checker scarp --env SIGFACTORY_LOST_KEYS=1 verification/lost_keys

At f6a6b337c no target has a type that misses its value.

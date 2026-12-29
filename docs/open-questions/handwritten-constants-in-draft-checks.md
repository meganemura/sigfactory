# When can a draft check replace a generated constant declaration?

## What is unsure

A plain gem with `module Example; VERSION = "1.0"; end` can have a
generated `Example::VERSION: untyped`. A draft declaring `VERSION: String`
inside `module Example` should let the checker read the code with that
signature. It is unclear which generated declarations a temporary draft
can replace while keeping the guarantees of the comparison.

## What the code does now

`bin/check-hand` overlays matching methods and instance variables.
It loads both constant declarations, so the checker reports a duplicate.
Full regeneration replaces the generated declaration with the handwritten
one. The existing draft loss inventory has no constant slots.

## Size

One constant in a minimal plain gem is enough for the duplicate to stop
the checker from reading the Ruby file. The frequency across projects is
unmeasured.

## What would settle it

A replacement rule must preserve annotations and report genuine duplicate
declarations. A draft of `Example::VERSION: untyped` over a generated
`Example::VERSION: String` must retain the original type or report its loss.
Check that an example with a handwritten enclosing namespace still works
after full regeneration. Check assignment evidence separately before
crediting the constant's type.

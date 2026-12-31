# Where delayed super gets its arguments

Run `ruby verification/experiments/delayed_super/compare.rb` from the repository
root. This experiment records Ruby 3.4.10 behavior. It makes no claim about
other versions or other ways to construct methods.

A class method installs an instance or singleton method with a block.
After the installer returns, a separate call invokes that method. The parent
records the positional arguments, keywords and result of calling the block.
Tagged values distinguish the installer (early) from the invocation (late).

| Expression inside the installed method | Positional | Keywords | Block |
| --- | --- | --- | --- |
| `super(...)` | early | early | early |
| `super(:prefix, ...)` | prefix then early | early | early |
| `super()` | empty | empty | early |
| `super(*args, **kw)` | late | late | early |
| `super(*args, **kw, &blk)` | late | late | late |
| `super(&nil)` | empty | empty | none |
| bare `super` inside `install(...)` | early | early | early |

The last row depends on the exact installer signature. Adding one unused
leading parameter to `install(...)` made bare `super` raise a RuntimeError
about implicit arguments. It also raised for the sampled rest and keyword
rest signatures. A rule that always discards bare `super` in a method defined
by a block would miss a reachable parent call.

Each installation is invoked once. The experiment varies presence of each of
the three inputs independently at both times. Each expression runs directly,
in a lambda, in a map block and inside begin/end. Only forwarding installers
use expressions containing `...`. Repeated invocation of the same installation
and mutation of input objects are outside the comparison.

The 22,528 comparisons comprised 18,432 explicit calls, 512 bare calls
that forwarded and 3,584 bare calls that raised.

A separate probe prints positional counts for three invocations after one
installation. On Ruby 3.4.10, `install(*args, **kw, &nil)` with empty inputs
gave `[1, 1, 1]`. Adding a leading empty splat as
`install(*[], *args, **kw, &nil)` gave `[1, 2, 3]`. The probe reports this
observation separately because it may depend on interpreter implementation.

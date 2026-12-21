# Literal boolean keywords beside held arguments

In the partial Campfire test boot of 8a58768a on 4469f1a4, 134
parameter decisions cited untyped values. The final parameter inputs
for two resolved calls had lost both literal boolean keyword values.
A fresh Scarp 0.3.3 calls document against the generated signatures
reported bool for both. An initial attempt to fill missing Scarp
values was discarded. Repairing the saved final inputs changed one
decision, which is a sensitivity check only.

On 50a6797a the default line hold erases all arguments when a local
can have a different value after a block. With body inference and
SIGFACTORY_BOOLEAN_KEYWORDS=1, retain a keyword only when the checker
already supplied bool and the source value is exactly true or false.
Neither literal depends on a local. Require successful parsing, one
source call per line and selector, positional count agreement, exact
keyword names, no splat or duplicate keys and a resolved call.
Keep positional arguments and nonliteral siblings held. Collection
holds and all-caller checks still apply. The option assumes accurate
checker locations and stable dispatch. It is unproved and off by default.

A small gem with a block reassignment passed the affected local and
a literal on the same line. Across 0, 1, 0 in one directory, Scarp
generated untyped, bool, untyped for the keyword and the private
method returning it. The adjacent local and caller result remained
untyped. Each frozen check passed. Without the reassignment both
plain and nested controls already inferred bool. No ordinary main
or real application gain is claimed.

## Paired partial Campfire replay

Campfire 8a58768a, 190 app and lib files, partial test boot, Scarp
0.3.3, 152f9bde on 50a6797a, types_from_bodies enabled. Two copies
of the same input regenerated signatures from scratch in three rounds
with SIGFACTORY_BOOLEAN_KEYWORDS set to 1 then 0. Each ran sigfactory
rbs, stats --frozen --json and check --json --no-baseline --frozen
under bundle exec.

Exactly one generated signature changed. The private send_over
parameter reused went from untyped to bool. Inferred parameters rose
from 12 to 13. Body-derived results stayed at 3 and inferred instance
variables at 30. Both runs reported 30/888 typed returns and 3277/5254
typed calls, including 67 calls classified as errors among all calls.
Both emitted 97 diagnostics (69 errors and 28 warnings). Comparing
the ordered JSON objects found only a type variable identifier changing
from T(46) to T(53) in one message. False findings were not adjudicated.
No verification evidence was available. This is a local experiment,
not a main KPI. Keep disabled pending call and formal binding checks.

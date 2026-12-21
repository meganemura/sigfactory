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

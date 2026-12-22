# Escaped reflective writers (1552.19)

Against 06cde032, a bound method or alias for instance_variable_set
can receive a computed slot after the writer has escaped. The ordinary
request reader then promises a request while the action observes 7.
Application analysis now invalidates every guarded slot on a literal
writer escape or an unknown slot. A direct send with a literal unrelated
slot remains precise. Library audits still require positive write evidence.
Constructing the selector from fragments or injecting code outside the
scanned sources remains outside this check.

Reproduce with bin/probe -j 2 --base 06cde032 test/probes/reflective-writers.
Both cases lose the false promise on both checkers (4 gone, none new).
Local Writebook with body inference, Ruby 3.4.10, test SQLite, no
collection, 117 fixed app/lib files, Scarp on 3322 calls, falls from
2366 to 2324 typed calls. Diagnostics stay at 286, inferred methods
181 to 180, parameters and ivars both zero. A concern writes a computed
slot on self. The existing receiver overlap check admits all guarded
owners for that module. Retain the loss pending stronger evidence.
These are local observations, not a Targets run.

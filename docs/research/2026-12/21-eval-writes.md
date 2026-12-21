# Instance variable writes in an interpolated macro

Base 688acc43. A computed class_eval may write any variable. A macro
with one observed identifier can be more precise if that observation
covers every invocation. SIGFACTORY_EVAL_WRITES=1 under types_from_bodies
tests this hypothesis. It is disabled and independent of the method
replacement scan.

Require a unique macro accepted by Redefined.macro_calls. Cross-check
Redefined.interpolated_calls. The first positional argument must always
be the same symbol identifier. No earlier statement may change the
binding. Optional keyword expressions are restricted to bare calls.
Every interpolation must read that required parameter directly.
Parse the instantiated source and require only instance definitions.
Feed the resulting text through the existing literal eval write scan
at the exact file and byte offset. Preserve explicit assignments and
unknown write effects inside the definitions. Never evaluate the source
to derive types.

Unproved premises include complete caller discovery, ordinary symbol
conversion, primitive eval dispatch, no invisible hooks on method
installation and preservation of the argument through keyword defaults.
A dynamically selected macro call with a further argument or another
input symbol invalidates the experiment. Indirect aliases, external
invocations and runtime changes still require independent review.

On the saved 117-file Writebook app/lib snapshot one macro site matched.
The other dynamic write still held the inventory. Substituting only
the four hypothesized names at that second site in a separate static
experiment exposed another independent veto from the macro. Replacing
both yielded 14 candidate variables, versus zero for either alone.
This is a count of vetoes removed from saved decisions, not measured
application gains. No production name or renderer assumption changed.

Run bundle exec bin/probe --env SIGFACTORY_EVAL_WRITES=1 test/probes/eval-writes
and repeat with 0. Both checkers leave both readers unknown with
the switch off. With it on, both give Integer or nil for the reader
unaffected by the generated method (observed 1). Both still withhold
the reader when the generated method stores a string. This check
does not establish definite initialization or exhaustive dispatch.

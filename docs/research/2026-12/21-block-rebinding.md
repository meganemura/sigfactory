# Block and lambda defaults can skip assignments

On d9bd12a6 the method parameter guard covers defaults of a def.
A closure has another frame. An assignment to its own parameter at
depth zero is invisible to the outer local analysis, even when the
closure returns that parameter. Passing both arguments skips the
default. With only the first argument the same body sees the write.

Run bundle exec bin/probe -j2 test/probes/overload-arguments/block_default_cases.rb
with body inference and no experimental switches. Both Steep and
Scarp report Integer or nil for the map result and Integer for the
lambda. Ruby returns a String in both supplied cases.

During the existing walk mark a local write anywhere in an optional
closure parameter expression. Refuse the enclosing method and outgoing
call and instance variable evidence on its lines, including cases
where the result travels through a copy. This deliberately includes
writes inside deeper closures. It does not prove those closures run
or that every held result depends on the write. Plain literal defaults
and local assignments outside defaults remain eligible.

Prism scan of app and lib in Lobsters, CodeTriage, Campfire and
Writebook covered 139, 70, 190 and 117 Ruby files. Among explicit
BlockParametersNode lists we found eleven optional values in Lobsters
lambdas and none in the other targets. None contained a local write.
No gain or loss is expected on these sources.

The new regression test failed on the base. After the guard, 16 tests
and 67 assertions passed. Scarp at hint severity and Steep both passed
on reassigned.rb. Both checkers now leave both supplied cases untyped.
The literal control remains String on both checkers (4 HOLE and 2 ok before, 4 untyped and 2 ok after).

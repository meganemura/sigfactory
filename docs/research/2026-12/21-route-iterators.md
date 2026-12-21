# Route parameter iterators and escaping stores

On c8958320, a required path segment can acquire an invalid String
contract after a controller assigns through an iterator result.
With Rails 8.1.4.1 in Shop, each, each_pair, each_key and each_value
with a block all returned the identical ActionController::Parameters
receiver. Writing an array through the result changed the subsequent
read to Array. RouteReach.writes_in reported no write for each of
these cases. An ActionDispatch request with a plain Hash parameter
store also returned that store from to_h and to_hash.

Remove the iterator names from both safe-read lists and use the hash
list for request.params and request.parameters. Treat a possible
escape as an unknown write. A block iterator in a nonfinal statement
with no arguments discards its result. Continue scanning its block
for mutations. Keep the veto for assignment, chaining, final position
and a returned enumerator. This relies on standard Ruby sequencing
and ordinary Rails dispatch. It does not prove general alias safety.

The new test failed against the original route implementation.
Run bundle exec ruby verification/contracts/gems/actionpack/route_parameters/route_reach_test.rb
for the route decisions. All 19 tests and 68 assertions passed.
The first conservative change affected one class in a static replay.
Allowing discarded iterator results restored that classification.
Comparing RouteReach.summary write sets for local source copies with
the original found no changed classes or modules across 171 Campfire,
112 Writebook, 136 Lobsters and 61 CodeTriage Ruby files. The latter
two are lib snapshots. These are source checks, not Targets or
declaration coverage. Expected benefit is removal of invalid
signatures. No coverage increase is claimed.

# Boolean defaults at a private call boundary

Base f0e3571a. A missing keyword does not supply nil. If the only
formal has a literal boolean default, omission binds a boolean.
Require a private definition on the exact owner outside the replacement
set, an omitted call and an explicit bool witness. Reject competing
targets, spreads, forwarders and unknown values. Another formal could
reassign the keyword in its default expression. A replacement body
could change the default to an integer. Exhaustive callers and correct
lookup remain assumptions. No proof or promotion is claimed.

Run bundle exec ruby -Itest test/boolean_default_test.rb with
SIGFACTORY_CHECKER=scarp and steep separately. With types_from_bodies
enabled the fixture toggles SIGFACTORY_BOOLEAN_DEFAULTS off/on/off.
One optional keyword and its return each move from untyped to bool
and back. The three controls stay untyped. Frozen checks pass in
both modes (22 assertions per checker). Parameter tests pass 37/361.

Campfire 8a58768a, 190 app and lib files. Inspect the Assigned::Code
definition of User#close_remote_connections and look up its path and
start line in ClosedWorld.replaceable_defs. A computed public_send
blocks the definition. The switch alone therefore contributes zero
at this candidate. Test bounded lookup separately before estimating
joint gains. No default or application coverage increase is claimed.

## Lookup replay

Using BoundedLookup.narrow from 7cf96f5f on the same texts and app
facts, Redefined.reasons_for goes from 869 keys to 8. The definition
loses its replacement reason. The saved Scarp calls still include a
third call in User::Bannable with no_method and no method_decls,
alongside two exact User calls (omitted and bool). The exact-target
guard cannot use that third call as evidence. Check concern inclusion
and private dispatch before proposing a combined run. These are
inventory observations, not an end-to-end run.

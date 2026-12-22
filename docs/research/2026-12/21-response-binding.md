# Collector identity before format registration

Inference Analysis reported 29 more Lobsters decisions when enabling
SIGFACTORY_RESPONSE_BLOCKS on a joint configuration. The inference
requires each followed block to write on the controller. The contract
for the normal collector does not govern a replacement receiver.

On f0e3571a a synthetic controller called eval("format = other") before
format.html. The alternate receiver ran the block using instance_exec.
Ruby wrote @x on that receiver and left the controller unchanged.
The baseline outline reported no cross-object write. A literal eval
can rebind an existing local without an assignment node in the enclosing
tree. The experiment now follows direct registrations only up to the
first unsupported statement. It permits a direct scalar literal ivar
assignment, ordinary no-argument registrations with an optional literal
block, and no argument effects or block forwarding. It skips singleton
class scopes. The outer respond_to block still relies on the existing
contract. Escapes via library hooks and changes to dispatch after boot
require independent checks before promotion.

Run bundle exec ruby -Itest test/response_blocks_test.rb. Two new tests
failed before the change. Seven tests with 44 assertions passed after,
including a runtime control, a collector escape and a singleton class.

For Lobsters 264d5897, read 139 Ruby files in app and lib, using 46
controller names from class headers and 37 format names remaining after
ClosedWorld.may_define?. Outline.responded_blocks selected 112 blocks
before and 110 after. Both omitted blocks contained no ivar writes.
The same 44 write occurrences remained when summing ivar_writes across
blocks, including nested duplicates. These counts do not measure slots.
Next compare generated declarations under matched boot conditions.

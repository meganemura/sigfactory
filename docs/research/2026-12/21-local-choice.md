# Current-document evidence for a constructor result

CodeTriage b1041cb passes a local initialized by a two-argument
constructor to a private keyword. The conservative argument screen
on a1451a64 can lose this type. Scarp 0.3.3 prints a single method
name and the expected instance type for both an ordinary constructor
and an overloaded singleton new accepting true or false and returning
an instance or nil. Counting method names cannot separate these cases.

With SIGFACTORY_LOCAL_CHOICE=1, use only the same checker document's
local write. Require results and whole-overload fixes, direct assignment
from a constant receiver with local positional inputs, an exact call
range, one matching nominal receiver and declaration, one local row
by source start and name, and identical non-loose result types.
Earlier rounds do not certify any call. Nested calls, argument splats
and missing evidence stay under the conservative screen.

Run SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest test/local_choice_test.rb.
On a generated fixture with types_from_bodies enabled, off/on/off
gave untyped, ::Packet, untyped for the private keyword with frozen
checks. The independent checker fixture uses explicit RBS solely to
exercise a conflicting library overload. The local and the forwarded
argument remained untyped. Two tests passed with 15 assertions. The
focused Steep check of ScarpProject passed.

This experiment assumes Scarp accurately reports ambiguous choices and
the signature matches runtime dispatch. It does not establish either
premise. Keep disabled pending independent checks of merged declarations,
aliases, custom constructors and stale results. Estimated opportunity
is one CodeTriage parameter. No application gain has been measured.

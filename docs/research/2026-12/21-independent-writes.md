# Independent scalar writes beside collection mutation

Inference Analysis reported a broad experiment on changed collections
that recovered 16 slots on Lobsters and 5 on CodeTriage with result flow
enabled. That experiment included calls and other right-hand sides.
Here the question is whether a narrower rule can retain a direct scalar
write without releasing any argument or changing result-flow policy.

Base 50a6797a. SIGFACTORY_SCALAR_WRITES=1 relaxes only the collection
line hold on an ordinary instance variable assignment whose value is
a plain scalar literal. Require a successful parse, an exact file, line
and destination, no second instance variable write on that line and no
known unsafe collection destination in that file. An unrelated hold
still wins. Calls, synthesized assignments and method results keep the
old collection holds. This assumes the checker maps assignments back
to source accurately. It does not prove alias tracking complete.

With types_from_bodies enabled, run test/scalar_write_test.rb under
bundle exec ruby -Itest with SIGFACTORY_CHECKER set to scarp and steep
in turn. Off/on/off recovered one String instance variable in the
middle run. Alias, element, shared-line and block copies remained
without a concrete declaration. Each checker passed 16 assertions
including frozen checks.

A static inventory of app and lib Ruby files used Assigned::Code,
reflected exposures, named methods and held hashes with result flow on.
It omitted boot-specific readers, templates and related classes.

| Source | Files | Held lines | Eligible writes | Distinct spellings |
| --- | ---: | ---: | ---: | ---: |
| Lobsters 264d5897 | 139 | 1336 | 23 | 7 |
| CodeTriage b1041cb | 70 | 396 | 1 | 1 |
| Campfire 8a58768a | 190 | 196 | 0 | 0 |

Each spelling may belong to several owners and a single slot may depend
on several writes. No target coverage gain is inferred from these counts.
Next compare actual declarations and evaluate separate evidence for
method calls with independent arguments. Keep the switch off.

## Interpolated strings

On a9658b7b the remaining Lobsters assignment expressions include seven
interpolated strings and nine calls to new on a constant. A constructor
can be overridden. Interpolation has a more limited premise. When it
completes normally the outer assigned value is a string, even if Ruby
read a changed element while building it. A nonlocal exit does not
complete the assignment. This does not justify typing an embedded write
or the element. Keep other holds and the checker's own assignment type.

With SIGFACTORY_SCALAR_WRITES=1 the additional disabled switch
SIGFACTORY_STRING_WRITES=1 changes the source inventory above from 23
to 30 eligible writes on Lobsters, still seven spellings. CodeTriage
and Campfire do not change. These sites may help complete evidence for
a variable written in several places. No application slot count follows.

The synthetic app now includes a string built from an array read and
another with an embedded write on the same line. With both switches off,
only scalar writes on, both on and both off again, the first gains a
String declaration only in the third run. The shared line remains held.
Steep and Scarp each passed 25 assertions including frozen checks.

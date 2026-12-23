# Writes of an instance variable that a rule must reach

Forms in which code of the app writes an instance variable of another class's object, against the type sigfactory writes for the variable.
A row says HOLE where the type does not hold the value that Ruby gives.

    bundle exec bin/probe verification/variable_writes/plain
    bundle exec bin/probe verification/variable_writes/shop
    bundle exec bin/probe verification/variable_writes/late

`plain/` holds projects of one text, `shop/` and `late/` run in a booted copy of the shop. `plain/cases_hosted.rb` reads `test/probes/write-reach/cases_names.rb`, which the commit below has.
In `shop/`, the case LT1 is the control. In `late/`, the cases KS40 to KS44 are.

At commit 386dfe24bdd998c283ba90aba2e6480b7d837944, on Ruby 3.4.10, the plain cases give 60 HOLE with scarp and 61 with Steep, and the two booted folders 12 for both together. They come from five causes:

1. A module mixed in late, or in code that the boot did not run, brings the modules that it includes (M2 to M6, R11, R16, X7, KS45).
2. A module under a second name: a constant that holds it, a copy by `dup`, or a name found through the nesting or the superclass (A1 to A8, G11, G13, X8, L1 to L4, L9).
3. A superclass that the text does not settle: a condition, a proc, `const_set` (F1 to F6).
4. A def on `Object`, on `Kernel`, or at the top of a file, which runs on every object (S3, S5, O3 to O5, G8, G10, X4).
5. A class or module statement in a block, whose header and body no other reader takes (C2 to C11, K1 to K9, KS46).

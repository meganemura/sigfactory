# Mutually dependent instance variables

Decision: stop this experiment. No default change or integration request.

At Lobsters 264d589, manually supplying nullable declarations for @user
and @edit_user exposed 137 more receivers among 9,892 calls on 042ead99.
Raw diagnostics grew by 114. See verification-catalog.md at 000548ee,
“Ivar closure replay at the checker boundary”. This measures a ceiling.
It establishes neither safe calls nor a count of false findings.

The hypothesis was that the existing fixed point could already carry a
seed around the cycle if unrelated dynamic module hosts stopped blocking
every same-named write. In app and lib Ruby sources, Outline.variable_reads
found reciprocal distinct names only in Lobsters among the four targets.
This screen misses indirect cycles and does not measure calls.

With types_from_bodies enabled, compare SIGFACTORY_IVAR_CYCLE=0 and 1.
Run SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest test/ivar_cycle_test.rb
and repeat with steep. The frozen box.diff gains two nullable slots and
three method returns in four rounds. Making Other inherit Box lets replace
write a string, so neither slot may narrow. At 8782a33f changing Other to
Object also let replace return a string through read, despite Integer | nil
in the candidate. Implicit roots disappear from the superclass map.
Also a static Writer mixin widened seed even though its RHS is always 1.
The final replay withholds both cases.

Verify booted the same 298 Lobsters files on 872956b4 off and 8782a33f on.
All 913 generated RBS files matched byte for byte. Both runs reported
333 methods, 60 instance variables and two parameters. The new guards
only reject additional candidates. No separate final boot is claimed.

The model includes have unresolved library ancestors in the source scan,
and unresolved constant writes prevent excluding hosts. Even perfect host
separation would still require independent writer coverage for concerns,
an accurate type for a fresh duplicate, and evidence that the copy back
reads a saved record despite intervening calls. A successful update alone
does not establish that premise (IvarCopy.guarded). A nullable declaration
also does not justify the reads. More rounds cannot supply these facts.
Reconsider only with evidence for those conditions and a replay showing
useful typed calls. Keep the branch as a negative result.

# Stable arguments and two neighboring inference rules

Run with Ruby 4.1.0. Use a separate checkout of the base revision for the
original rules. Set STUDY to the absolute path of this directory.

From the base checkout at d4dc35c52, with the shop bundle installed, run

    bundle exec ruby -Itest "$STUDY/units.rb"
    bundle exec ruby -Ilib "$STUDY/witnesses.rb"
    bundle exec ruby bin/probe "$STUDY/probe_cases.rb"

The first command runs the unit tests with one change at a time. Check for
errors and skips separately. The second compares each decision with concrete
Ruby values drawn with Hegel. The checker rows are synthetic, including a
deliberately omitted arm. An accepted Integer is refuted by any other value.
The last two columns count refutations before and after the edit.

| Edit | Witness or condition | Outcome |
| --- | --- | --- |
| overwrite | A later keyword splat can replace the key | Required |
| dynamic | A computed key can equal the earlier key | Required |
| position | A positional splat can move the next value | Required |
| shared | Two calls on one line disagree about a stable key | Required |
| owner | The same variable name on another class can hold an unrelated type | Required |
| arm | A mutable collection affects which branch runs | Required |
| empty | A literal empty hash contributes no keys | Candidate |

The candidate drops only literal empty splats from the backward scan.
A later unknown key still ends the scan. The four neighboring cases exercise
both orders, a nonempty literal and a computed key. No timing shortcut was
identified among these checks. The rules for a missing owner or an unobserved
return arm have no proposed relaxation.

From the checkout with the change, run

    bundle exec ruby -Itest "$STUDY/units.rb" overwrite dynamic position shared owner arm
    bundle exec ruby bin/probe "$STUDY/probe_cases.rb"

Use different probe cache directories. The probe reads the value back
through an instance variable. This avoids using a polymorphic identity
method as a concrete result. The two positive cases can return nil before
the first write. The other cases must stay conservative.

The inventory script reads the app and lib directories of the current
working directory. Run each version with its own library on the load path.
It counts the keywords accepted by the actual reader. Counts for an
attribute and a write in the same file, or an append before a branch, are
syntactic controls only. They cannot establish a type or a shared owner.
Compare generated signatures separately.

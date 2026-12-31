# Positional block parameters from one array row

The input is the list of values after Ruby has decided to unpack a row
for an ordinary block with multiple positional parameters. Each position
has a fallback value. Required positions use nil. Optional positions use
the value of their default expression when reached. An explicit nil is a
supplied value and never selects a fallback.

The theorem `complete_row` shows that a row matching the parameter count
is returned unchanged by the binding model, regardless of defaults.

The Lean model computes the result width and each position, discarding
surplus elements. The theorem `typed` requires the fallback to satisfy the
position's predicate only when the row is too short. The model concerns
completed bindings. It assumes resolved values and does not evaluate
default expressions or model their effects. Rest arguments, post
arguments, nested patterns and strict lambda arity are outside its scope.

Ruby compares four required positions and a block with two trailing
defaults over 3,906 rows of lengths zero through five. It checks the
order of default evaluation too. There are 156 short rows and 750 with
nil supplied at the fourth position. Separate examples illustrate one
parameter, an indexed yield, a hash pair and conversion through to_ary.

## How often is width visible?

On ddc4bde0d the Prism scan counts 2,727 calls with at least two leading
required block parameters. Of these, 2,624 have only plain required
parameters in the parameter list. The eleven iterator names in measure.rb
select 2,045 sites. Five have a nonempty literal array receiver containing
only literal rows of exactly the required width without splats.

A separate check matches a depth-zero local receiver to a required
positional parameter by name and reads its adjacent inline input signature.
Of 59 Array inputs, 57 have explicit tuple elements and all 57 widths
match. All 229 Hash inputs have two block parameters. No return annotation
is used to select a match. This does not establish the receiver's type at
the call, rule out reassignment or overrides, expand type aliases, or
prove a gain in inferred types.

Among the 57 tuple sites, 18 have a single same-name local read and no
same-name local write in the method body and parameter list. At 17 sites
a same-name read also appears as a direct argument. One site has a local
write, with the iterator on its right side. No same-name write ends
before the receiver read. No direct call or indexed update in the scan's
mutation list matched. These are overlapping, method-wide syntax checks.
The replay shows why even a stable outer binding is insufficient when a
shallow copy still shares its inner rows.

Run from the repository root.

```sh
(cd verification/lean && lean -E hasSorry ../experiments/block_rows/Rows.lean)
ruby verification/experiments/block_rows/replay.rb
bundle exec ruby verification/experiments/block_rows/measure.rb
```

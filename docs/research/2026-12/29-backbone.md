# When does a shared source fix a result?

Base `45f3a80f4`. Run from the repository root.

```sh
ruby -W0 -Ilib verification/experiments/table_closure/chain/discover_test.rb
ruby verification/experiments/keystone_backbone/shop.rb
git submodule status
```

## Can agreement survive local filtering?

The existing guard test passed (2 tests in the file, 13 assertions).
Of eight assignments two survive. Guards vary and the result is String.
Dropping one implication admits (false, true, false).

In synthetic Shop, two copies X and Z share a product tag Y through
X = Y and Y = Z. A quote returns String for equal tags and Integer
otherwise. A local pass even removes values without support in each
individual table, in every direction, to a fixed point. This includes
ordinary forward propagation. Without a seed every value has support
in each incident table. The two copies nevertheless agree in every
solution. We count three tag positions and one result.

First seek a witness, then exclude each witnessed label separately.
Compare each completed search with Cartesian enumeration. The cap
counts visited prefixes per query. Each row below applies separately
at each domain size n from 2 through 8.

| Shop | Models | a Local | b Extra | c Varies | d Conflict | d Cut |
|---|---:|---:|---:|---:|---:|---:|
| Copies | n | 0 | 1 | 3 | 0 | 0 |
| Add Integer for last matching pair | n+1 | 0 | 0 | 4 | 0 | 0 |
| Drop either copy or the outcome table singly | n² or 2n respectively | 0 | 0 | 4 | 0 | 0 |
| Require Integer | 0 | 0 | 0 | 0 | 4 | 0 |
| Seed X with zero | 1 | 4 | 0 | 0 | 0 | 0 |
| Copies with five visits per query | n by oracle | 0 | 0 | 0 | 0 | 4 |

With two tags, removing X = Y admits (1,0,0,Integer).
A single additional row (1,1,Integer) suffices even with both copies.

## Which candidate extensions preserve the result?

For any nonempty set of tags and outcome relation R, possible results
are exactly the union of R(t,t) over tags t. Equality forces this
diagonal and each diagonal row extends by taking Y = t. Thus the union
must be a singleton. Off-diagonal additions cannot change it.
For three tags add any subset of the nine missing outcomes.
All 512 checks agreed. The 64 subsets avoiding the diagonal each gave
(a,b,c,d) = (0,1,3,0). The other 448 gave (0,0,4,0).
These are variations of one position. No frequency estimate follows.

A Ruby application needs faithful tag identity across both reads,
coverage of every normal dispatch and outcome including nil, and a
valid mapping of each label to a type containing its values. Mutation
between reads or an unlisted override can break the argument.

## Next measurement

All four pinned gitlinks are uninitialized here and no disposable
generated projects were found. Application counts are missing.
Can existing candidate tables retain a common source through two
transfers, or do they record only independent sets? Compare a shared
source to two independent reads before applying the diagonal test.

## Do shared sources force types in the four pinned graphs?

The source-only Chain::Source path works without generated projects.
For each of the four gitlinks at 06c45651f, read the URL from
.gitmodules and the exact commit from git rev-parse HEAD:verification/targets/NAME.
Fetch only that revision into a private bare repository, verify FETCH_HEAD,
and extract git archive FETCH_HEAD app into a fresh temporary root per pin.
Use only static parsing. No application code runs.

```sh
b=verification/experiments/keystone_backbone
ruby "$b/components_test.rb"
ruby "$b/components.rb" "$root1" "$root2" "$root3" "$root4"
```

Use branch and short-circuit edges, coarsen true and false to bool,
and leave a target unconstrained if any input stops or requires message
lookup. Count 3,984 lexical slots. Both readings use Graph.close on
these same rows. The comparison concerns source candidates only.

| Constraints | a Forward | b Extra | c Alternative | d Conflict | d Cut |
|---|---:|---:|---:|---:|---:|
| Agreement implies result | 200 | 0 | 3,784 | 0 | 0 |
| All inputs equal result | 199 | 81 | 3,692 | 12 | 0 |

For implication, assign every unresolved position the same fresh label.
If inputs agree on a literal-derived label, closure already fired.
If they agree on the fresh label, the output is unresolved too.
Two fresh labels therefore give two checked whole-graph witnesses.
This proves zero additional fixed positions for this semantics whenever
the domain admits both fresh labels. Sharing alone is insufficient.

For equations, solve each connected component separately. Along any
path equality forces one common label. Conversely any label satisfying
all component literals extends to every vertex. Excluding the first
solution therefore decides each position. Different literals give
a conflict, including one previously forward position across the
conflicting components. The full conjunction is inconsistent. The 81
are component-local conditional findings. Cartesian checks on 343
three-slot graphs agreed at all 1,029 positions.

The 81 comprise 63 methods, 11 fields and 7 parameters. Labels are
75 nil, 4 String and 2 bool. Adding a fresh class and allowing nil
at every position preserved all 81 individually. Removing all rows
with multiple inputs admitted alternatives at all 81. Disabling branch
and short-circuit extraction together retained 17 identical extras.
These controls change constraints separately from domain widening.

A minimal failure is a method returning either nil or an unknown
parameter. The equation forces the parameter to nil. A String argument
and a nil branch can coexist in Ruby. A shared lexical slot alone proves
neither a single runtime value nor a monomorphic type. No type is proposed
for release. Next, allow distinct inputs and their exact union at the
output. Can cycles or shared inputs force a union without monomorphism?

## Can exact unions rescue the 81?

Run on the same private roots.

```sh
ruby "$b/unions_test.rb"
ruby "$b/unions.rb" "$root1" "$root2" "$root3" "$root4"
```

Each slot ranges over subsets of the project's literal labels.
The empty set means no normal outcome. Each complete row takes
the union of its inputs. Opaque slots are free. Forward evaluation
waits for every input to be known. Count (a,b,c,d) = (211,0,3773,0),
including 11 forward unions of multiple tags. The same counts hold
with a fresh tag. All 81 equality extras vary under union semantics.

Iterate from empty everywhere and separately from the full set
everywhere, leaving free slots at their initial bounds. Monotonicity
preserves both bounds on every solution. Each changing sweep moves
at least one bit in one direction on a finite lattice. At convergence
both bounds are models. Equality decides invariance and unequal
bounds give two actual witnesses.

More precisely, the lower set consists of reachable literals along
input edges. For an unresolved slot, following unresolved inputs
reaches a free slot or repeats a vertex. The greatest solution keeps
the full set there and propagates it back along that path. Thus an
unresolved slot is fixed exactly when reachable literals exhaust
the domain. One fresh tag destroys every such extra.

For x = x union {A,B} and y = x, enumeration gives (0,2,0,0)
over A,B and (0,0,2,0) after adding C. The two models then assign
both positions either {A,B} or {A,B,C}. This concerns all fixed
points. A semantics requiring a least fixed point would change the
question. Actual branch coverage and dispatch remain open.

Next, can a dispatch table map multiple receiver tags, including
a residual unknown tag, to one result under explicit coverage
conditions? Compare known targets with an unconstrained residual.

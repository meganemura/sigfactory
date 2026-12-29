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

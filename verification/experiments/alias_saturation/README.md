# When alias propagation stops

A slot starts blank. Recording a runner fills it. Recording a conflicting
runner widens it to wild, which absorbs every later contribution. An empty
contribution leaves the slot alone. Count two remaining changes for a blank
slot, one for a known runner and zero for wild.

For a deterministic sweep over a fixed list of slots, `stable` gives a fixed
point within the remaining budget. From blank slots this allows at most
twice the slot count in changing sweeps, plus one comparison to detect
stability. Each output slot must be the merge of its input with some
contribution. The theorem `aggregate` combines repeated writes into one contribution in
their original order. The proof does not require monotone lookup or
establish that the chosen contributions cover every runtime target.

The Ruby model seeds every slot with send on each pass. Slot zero also
receives class_eval and each later slot receives its predecessor's current
value. Try all orders of this second group of writes. In reverse order
with three slots, successive states are WSS, WWS, WWW (W means wild,
S means send). The second pass adds no keys. Stopping there misses the
conflict at the last slot.

| Slots | Orders | Stale last slot at first size plateau | Most changing passes |
| --- | --- | --- | --- |
| 2 | 2 | 0 | 2 |
| 3 | 6 | 1 | 3 |
| 4 | 24 | 12 | 4 |
| 5 | 120 | 93 | 5 |
| 6 | 720 | 662 | 6 |

Full equality reaches all wild for every order here. This models a
flow-insensitive set of possible aliases, without executing Ruby aliases
or testing pattern overlap.

A second check assigns each of four slots a source from the four slots
or class_eval. This includes cycles and shared sources. Following source
edges independently predicts which slots widen. The size test misses
conflicts in 27 of 625 graphs. All agree after eight passes and remain
unchanged on the next pass.

Run from the repository root.

```sh
(cd verification/lean && lean -E hasSorry ../experiments/alias_saturation/Saturation.lean)
ruby verification/experiments/alias_saturation/measure.rb
```

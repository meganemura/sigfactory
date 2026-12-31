# Preserving a read across writes to similar hashes

A read of basket[:prices][0] depends on two cells. The first selects an
array. The second selects an element of that array. A shallow copy has
its own first cell but still points to the same array.

Paths.lean represents a cell by object identity and slot. Values are
numbers that can serve as references for the next step. For a fixed
root and key sequence, stable proves that disjoint overapproximations
of the original read cells and all written cells suffice to preserve
the result. The proof allows repeated writes and cycles. It requires
complete effects, including any writes performed by callbacks. It does
not infer allocation identities, model custom lookup or establish the
translation of Ruby operations. A conflicting write may restore the
original value, so the test is sufficient only.

## Replay

From the repository root run

    (cd verification/lean && lean -E hasSorry ../experiments/path_writes/Paths.lean)
    bundle exec ruby verification/experiments/path_writes/replay.rb
    bundle exec ruby verification/experiments/path_writes/pairs.rb

The replay starts with a fresh basket, a shallow copy or a direct alias
as the write target. Each of four steps writes a label, writes a note,
replaces the array, changes its first element or attaches the original
array. Each trace checks the label and first price. Of 3,750 reads,
1,230 change. Retaining a read predicts its initial value.

| Conflict test | Retained | Wrong |
| --- | ---: | ---: |
| Slot alone, regardless of object | 816 | 0 |
| Same outer object only | 2,772 | 385 |
| Initial sharing only | 2,403 | 98 |
| Initial sharing or attachment anywhere | 2,209 | 0 |
| Track replacements and attachments in order | 2,387 | 0 |
| Observed targets by identity | 2,387 | 0 |

The ordered test starts from the initial sharing bit. It tracks whether
the target still points to the original array and whether any element
write hit it. Its decisions are checked against observed identities on
each path. The replay supplies exact operations and initial sharing.

## Isolated CLI pairs

The last script generates eight temporary gems. One class only reads
its fresh hash. A separate class changes a note on another fresh hash.
Bits from low to high select matching label, prices and note key names.
Both methods return the same string in Ruby for every mask. On 07a9864e1
the first reader gets ::String for 000 through 110 and untyped for 111.
The script reports the installed CLI result to allow later improvements.
This measures the effect of the paired examples. It does not identify
which internal check caused the difference.

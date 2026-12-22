# Independent contract changes

A shared generated file can conflict even when two changes touch disjoint
methods. Keep one document for each contract folder, including all rows
it contributes. Sort by the full contract name before checking the combined
set, so directory order cannot change dispatch precedence or hide duplicate
members. Group reviews by gem and give each reviewed method one stable
path. Reviews of the same method still need reconciliation. Preserve the
lexical review key order. Count contract folders directly and render the
index locally with `ruby verification/contracts/list.rb --index`.

## Before migration

The synthetic test in `verification/contracts/split_test.rb` creates a
temporary Git repository. Two branches add distinct contracts and reviewed
methods of the same gem and source file. Git merged the branches without
manual resolution. Reassembling the documents produced the exact expected
contract bytes and review entries. Incompatible formats, misplaced rows
and duplicate signatures are rejected. A bad input leaves both original
paths in use.

A synthetic load benchmark with 292 rows across 52 contract folders,
five premises per row, alternated the two representations and discarded
four warm-up pairs. Median uncached reads over 31 pairs took 35.0 ms for
the single document and 36.7 ms for the folder layout on Ruby 3.4.10.
This is a microbenchmark. The runtime memoizes the result.
The 1.7 ms difference does not justify a second release format. Retain
the ordinary gem build and test that the gemspec ships nested JSON files.
Recheck with real data after migration and report a difference above
roughly 10 ms to Integrate before considering a release workflow change.

The migration must use the main revision containing the library contract
changes in #593. The synthetic exercise establishes neither real contract
equivalence nor byte equality of generated RBS. Compare the full relative
path set and bytes of every generated RBS file on each pinned application,
with fresh generation in both arms and identical settings.

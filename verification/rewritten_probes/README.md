# The cases of test/probes, written another way

A guard reads the forms of code that its author thought of. The cases under `test/probes` are kept counterexamples, so the same case in another spelling with the same value asks whether the guard knows that spelling too.

`or_writes.rb` writes the first write of each local of a def as `||=`. The local is nil there, so the value is the same. It takes the plain case files alone, 2,121 rows at 67e7f23eb, and leaves out files that boot the shop.

    ruby or_writes.rb <checkout> <folder> 6
    bundle exec bin/probe --checker scarp <folder>/c0_cases.rb

The six parts take about 12 minutes, four at a time, on 4 cores.

| Head | Wrong |
|---|---|
| 67e7f23eb | 71 in the first 1,030 rows |
| 74cdf8836, the same rows | 12 |
| main 72664fcac, only those 12 rows | 11 |

The 12: `parts/leaving_cases.rb` 4, `parts/shared_cases.rb` 5, `hash/cases2.rb` k9, `signed-lists/kept_values_cases.rb` "or, ivar", and `tuple-results/cases.rb` "a binding", the one that main has right.

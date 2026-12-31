# Which fields need checking after a chain of copies?

For a field read on the final record, search the updates backwards. Stop at
the first patch containing the key, including an explicit nil or false.
Use the initial field if no patch supplies it. This avoids checking an
overwritten value for the final read. An earlier read needs its own check.

`Updates.lean` proves this selection agrees with folding the patches in
chronological order. The second theorem characterizes validity for an
arbitrary field predicate at the time of the read. A predicate on array
elements can depend on the heap at that time. Keeping a reference preserves
its identity but gives no guarantee about those elements.

The model assumes each successful copy stores the supplied references and
retains the others. To apply it to Ruby one must establish that behavior
for the dispatched methods, including initialization, and that reads return
the stored fields. The model does not establish those premises, check
intermediate uses, or predict whether construction succeeds.

## Replay

From the repository root:

```sh
(cd verification/lean && lean -E hasSorry ../experiments/data_updates/Updates.lean)
bundle exec ruby verification/experiments/data_updates/replay.rb
```

The Ruby fixture forwards keywords to Data. Each of three updates has
five choices per field including omission. The script compares object
identity with backwards lookup for all 15,625 histories. The final
predicate requires an array of strings and a boolean or nil. In 5,922
histories it holds. For each history the script appends an integer to
each of two equal but distinct arrays in turn, undoing each append.
For every valid result exactly one append invalidates it, even though the
record is frozen. The other array has no effect.

The last fixture reverses an array during initialization. Updating only
the flag reverses the retained array again, violating the copy premise.

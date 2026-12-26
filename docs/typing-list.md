# Read all remaining places by file

After full generation with inference on, run this in the app with a matching
sigfactory checkout. Keep the output private. It includes source code.

```sh
work=$(mktemp -d)
bundle exec ruby /path/to/sigfactory/bin/typing-list > "$work/list.json"
```

Compare `counts.untyped` with the last `stats --json` report's
`types.untyped`. Each entry under `files` groups the missing places of
a method or instance variable. Read its bodies or possible declarations,
the reason for each missing type and the possible callers. An instance
variable lists writes in method bodies. Follow its `possible_readers` to
the methods that use the value and inspect their `possible_callers` before
choosing a type. Readers include explicit reads and likely attribute
declarations. A block can change its receiver, another class can define
the same attribute in the file, and dynamic or inherited reads can be
missing. An empty list does not rule out a read.

A missing reason means the saved
rounds did not explain that place. A call with the same name may have
another receiver. Dynamic calls can be absent.

## Review handwritten claims before regenerating

Keep the original list from the same source revision and scope. After
writing signatures, run this from the app root.

```sh
bundle exec ruby /path/to/sigfactory/bin/typing-list --review "$work/list.json" > "$work/claims.json"
```

Read `prior_reason` next to each claim, even if the draft check was clean.
For example, if an argument was untyped at a call, check the producer
there before promising its type. Match by owner, method side and position
or keyword, or by instance variable. A null reason means no matching gap.
Already typed places, overloads and unsupported forms can have no match.
This reads saved evidence only. Check bodies, callers and leaks separately.

When you have a copy of the original `sig/` tree, include it as the
last argument to compare the old declaration with each claim.

```sh
bundle exec ruby /path/to/sigfactory/bin/typing-list --review "$work/list.json" "$work/before" > "$work/claims.json"
```

Read `previous` even for claims without a saved reason. Check all
overloads and any operations that a replaced interface used to provide.
These are whole declarations matched by owner and member. An empty array
can mean a new member or a form the tool cannot match. Neither a match
nor its absence establishes correctness.

If you already saved `sigfactory untyped --lines --json`, pass the file as
the last argument. The list puts methods with the largest estimated number
of affected calls first, then those with the most same-name calls. The
estimate is an upper bound. Neither number measures a gain. Generate again
before using reasons from a different revision.

## Find a lost type even when the total goes up

Save the entire signature tree outside the app before adding a batch.
Keep the source files, Steepfile and inference settings fixed.

```sh
work=$(mktemp -d)
cp -R sig "$work/before"
# Edit handwritten declarations. Check direct replacements first.
bundle exec ruby /path/to/sigfactory/bin/typing-loss --draft "$work/before"
# Repair any direct losses, then regenerate.
bundle exec sigfactory rbs
bundle exec ruby /path/to/sigfactory/bin/typing-loss "$work/before"
```

Use `--draft` before regeneration. It uses the same temporary signature
tree as `check-hand`. An old generated result can otherwise hide a missing
result in a new handwritten declaration. The draft report is marked
`"draft": true`. It cannot predict which other types will change during
inference. Always repeat the comparison without the flag after regeneration.

Exit 1 means at least one place is newly untyped. Read the JSON report
even if the total improved. A parameter slot gives its kind and zero-based
index or keyword name. Check any change in the number of places first,
since a new parameter can add a place.

For a single matching declaration the tool tries the earlier declaration
in memory. If that brings the type back, `restoring_line` shows the hand
file, line and previous RBS. Preserve the old argument when adding a
result, for example. Replacing the whole line may discard a useful gain.
The tool never edits files. A null line means it could not isolate the
change. For an indirect loss, split only the suspected edits in a fresh
copy and compare again. Verify the repair with full regeneration, checks,
the same tests and a fresh comparison against the original tree.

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
variable lists writes in method bodies. A missing reason means the saved
rounds did not explain that place. A call with the same name may have
another receiver. Dynamic calls can be absent.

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

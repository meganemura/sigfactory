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

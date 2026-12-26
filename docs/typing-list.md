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

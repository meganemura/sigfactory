# Check a written type

From this checkout, run `bundle exec ruby verification/leaks/run.rb --constants`.
Each example first runs the invented Ruby program to check that the method
accepts the wrong argument. It then looks for that parameter on its own RBS
line. The same eight changes run in the body, a test file and a Rakefile.
Use `--advice` separately to check both accepted and rejected inputs after
applying the suggested checks.

## Find five shared assumptions in a saved report

Keep the complete output of a successful `sigfactory assumed --leaks --json`
run. From this checkout, read that file without running inference again.

```sh
ruby verification/leaks/top.rb /path/to/leaks.jsonl
```

Each output row gives the count of distinct subjects and the one-based
`lines` in the saved report. Look up those rows for the signature locations
and source sites. As in the [roots report](../../docs/premise-roots.md),
only the same kind, site and reason share an entry. With no site the subject
takes its place. Repeated occurrences of a subject count once.

For an overview including derived types, give the script the JSON lines from
one successful `sigfactory assumed --roots --json` run instead. This preserves
the reported counts and skips reviewed entries. Unknown counts come last.
Ties keep input order. Neither report counts transitive dependencies.
The summary is a reading order only. Always keep the full report, including
unknowns, and regenerate it whenever the inputs change. Never concatenate
reports or treat an empty summary as evidence of safety.

Run `bundle exec ruby verification/leaks/top_test.rb` to check the summary.

## Read the complete saved list

With the same checkout that produced the report, run
`bundle exec ruby verification/leaks/render.rb /path/to/leaks.jsonl`
to recover the human-readable standard output of `assumed --leaks`.
This takes the leak stream only, not the roots stream. Keep the original
standard error separately for totals, entry checks and inference rounds.
The formatter does not verify freshness or prove that the input is complete.

Both helpers print the input row count on standard error. Compare it with
the original leak total for a leak stream, or the original number of roots
for a roots stream. A match alone cannot establish freshness or completeness.
The constant checks also exercise a stable class, which must accept a card,
reject an integer and leave no warning for the parameter.

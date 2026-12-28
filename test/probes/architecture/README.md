# Architecture control probes

These exercise the CI tool itself. There is no inferred type to ask
`bin/probe` about. Run them with the isolated bundle.

```sh
BUNDLE_GEMFILE="$PWD/verification/architecture/Gemfile" bundle exec ruby verification/architecture/check.rb
```

The check plants references in a temporary copy. It removes the final
newline before inserting them and ends one file with a comment. For
example, with the original append, a valid final line of `module Shop; end`
became `module Shop; endSteep::Project`. A syntax diagnostic on that line
was mistaken for detection of the forbidden reference. With a final line
of `# Shop`, the comment swallowed the reference instead.

Both cases must produce a diagnostic for the expected rule and constant
on a fresh line. A syntax error or an unrelated finding must fail the job.

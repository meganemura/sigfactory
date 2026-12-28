# Architecture control probes

These exercise the CI tool itself. There is no inferred type to ask
`bin/probe` about. Run them with the isolated bundle.

```sh
BUNDLE_GEMFILE="$PWD/verification/architecture/Gemfile" bundle exec ruby verification/architecture/check.rb
```

The check plants references in a temporary copy. Each control uses
a fresh one-line file at each control path after a clean scan. For
example, with the original append, a valid final line of `module Shop; end`
became `module Shop; endSteep::Project`. A syntax diagnostic on that line
was mistaken for detection of the forbidden reference. With a final line
of `# Shop`, the comment swallowed the reference instead.

Both cases must produce a diagnostic for the expected rule and constant
on a fresh line. A syntax error or an unrelated finding must fail the job.

Another valid file consists of the line `__END__`. Appended text becomes
data ignored by the parser. Replacing the copy makes all three endings
irrelevant. To repeat this probe, in a disposable checkout overwrite
`lib/sigfactory/booted/forms.rb` with each of `module Shop; end`, `# Shop`
and `__END__` using `printf %s`, then rerun the command above.

With `forms.rb` a relative symlink to `entities.rb`, writing both paths in
a recursive copy can replace the first probe by the second one. Repeat
the check with that link in a temporary fixture. Each reference must be
diagnosed independently. The controls therefore build fresh files in an
empty directory and copy only the rules. The normal scan still reads the
real library.

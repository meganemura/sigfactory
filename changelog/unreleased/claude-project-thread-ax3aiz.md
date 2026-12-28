- `sigfactory assumed --leaks` without `--json` prints one line for each place,
  with the number of written types that depend on it, the place with the most
  first. It reports progress on standard error and says that `sig/sigfactory/`
  changes while it runs. With a signature file, it judges only the types of
  that file, after the same inference rounds. The `--json` rows are unchanged.

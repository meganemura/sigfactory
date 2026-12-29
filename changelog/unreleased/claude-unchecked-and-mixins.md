- A generic module that your own signature mixes into a class, such as `include Enumerable[Item]`,
  now holds. sigfactory no longer writes `include Enumerable[untyped]` for the same module, which was
  read in its place.
- Where scarp checks the code, the errors for code it did not check now name scarp, not Steep.
- After the baseline count, `check` and `baseline` say how many of the diagnostics they print the
  baseline cannot hold.

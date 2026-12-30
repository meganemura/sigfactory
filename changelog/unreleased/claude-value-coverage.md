- `sigfactory stats` starts with `Value coverage`: of every place in the code that makes, reads, or binds a value, how many have a type, by kind.
  Literals and the names of classes are listed apart, and so is what was not counted.
  It needs scarp 0.4.11 or later. `--json` has it under `value_coverage`, and the line `Types` now says `declared places`, since it counts declarations alone.

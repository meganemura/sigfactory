- A template that is a file whose path the code computes, run at the top level
  (`ERB.new(File.read(path)).result` or `result_with_hash`), is read as a `load`
  of that file for the types from the code of methods: it no longer leaves every
  result of the project untyped. `sigfactory assumed` lists the line.
- The `config/sigfactory.rb` that `init` writes for a gem says what its
  `infer_types` line turns on.

# Temporary writes in Shop

Run from the candidate checkout using its test helper and gem. Set
`replay` to the absolute path of this directory in the evidence checkout.

```sh
out=$(mktemp -d)
SIGFACTORY_CHECKER=scarp READER_MANIFEST_DIR="$out" bundle exec ruby -Itest "$replay/replay.rb"
```

Use a new output directory for each head. Compare the per-case JSON
maps of RBS paths to SHA-256 digests and inspect the printed triples
(case, observed classes, emitted return types). Compare each case with
the same case on the other head. The runner expects the three reader
declarations to exist with one overload each.

Each fixture eagerly loads a fresh Shop, observes the three reads during
the temporary write and checks that the original application and zone
objects are restored. A method that captures public_send can invoke the
writer directly without passing a keyword. Requiring a matching keyword
therefore needs an independent reason to exclude that dispatch path.

This regression checks the current exact singleton contracts or untyped.
An untyped result is a withdrawal, including in the control. Review its
coverage cost separately. A missing declaration or changed contract shape
needs inspection. Passing examples cannot establish complete writer
coverage for arbitrary Ruby.

## A method on one response

Run the same command with `response_pair.rb` in place of `replay.rb`
and a new output directory. The test uses one workspace across four
generations, booting a fresh process for each observation. It compares
two instances of ActionDispatch::Response. Only one receives the
singleton method. A class declaration must account for both instances.

The two overrides should withdraw the return type. Removing them should
restore the control type and all original RBS hashes. Loss of the
control type is reported as a coverage regression. On d582857e both
overrides retained Rack::Headers for a receiver returning Integer.

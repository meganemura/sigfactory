# Prism child order across node classes

Run from the repository root with the locked bundle.

```sh
bundle exec ruby verification/experiments/prism_child_cases/compare.rb
```

The script parses the three text files as Ruby without executing them.
It walks the child fields in the order given by Prism's reflection API.
At each node it compares the resulting sequence with `compact_child_nodes`
by object identity, including the position of each occurrence.

The counts distinguish three kinds of evidence.

* Successful parses exercise 150 classes. Of 110 optional or list fields,
  85 occur both empty and populated. A field is counted once per class
  and name. These examples need only parse, not run as a shop application.
* An incomplete assignment produces a diagnostic and a `MissingNode`.
  Recovery is checked separately and contributes no valid syntax coverage.
* Copies made with `Node#copy` exercise the child readers of all 151
  classes. Each optional field is absent or present. Each list is empty,
  a singleton, or a sequence of three with the first child repeated last.
  The product within each class gives 1,064 copies, including a single
  empty assignment for a class without child fields.

Synthetic children can have the wrong class for their position. A copy
tests enumeration only. It does not imply a corresponding program exists.
The check assumes ordinary Prism readers and takes the field declarations
as given. It cannot detect the same omission in reflection and enumeration.

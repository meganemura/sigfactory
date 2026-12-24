# Ways a value reaches a partial's local

`ways.rb` renders the templates in `v/` with Action View alone, in the
bundle of an app, and prints what each local held. Conditions for a rule:

- A collection of mixed records keeps one `locals` hash: a later partial sees the record of an earlier element under its name.
- An object that forwards `to_partial_path` (a `SimpleDelegator`, a `delegate`) is rendered by the record's partial and is not the record.
- A write to `local_assigns` reaches the next element of the collection and the layout.
- `template: "orders/_x"` and a `layout:` give locals to a partial too.
- A local that the render leaves out is nil where the partial writes the name (`x = 5 unless defined?(x)`), and the helper's value where a helper has the name. A key written as a string gives nil.

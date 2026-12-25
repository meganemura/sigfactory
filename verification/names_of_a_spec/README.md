# Names that a spec's `let` gives, and lists of files to load

Two rules read what used to hold a whole app: `before { send(verb, path) }` counts for the names that `let(:verb) { "get" }` gives, and `Dir[File.join(__dir__, "tasks/*.rake")].each { |file| load file }` runs the files that the list holds, where each is a text.

`run.rb` has one form a booted copy of the shop (`FORM=<name>`). `Greets#greeting` gives a String, and in all but the forms named `right` a value from outside may give it another body, so it must stay untyped.

At f1332612:

| form | written type |
| --- | --- |
| a computed stub: `receive(ENV["NAME"])`, `receive_messages(computed)` | `String`, wrong |
| `def load(_file) = super(ENV["LATE"])` on the engine whose block loads the list | `String`, wrong |
| `load`, `require`, `try` with a computed path in a spec | `String`, and the same with no `let` |
| a file that a text of the app writes before the load | `String`, and main has the same for `load` of one file |
| the rest | untyped, as it must be |

A method of a gem's module that has the name of a `let` is a premise that `sigfactory assumed` prints.

At 3ca2c591 the first two rows are untyped. A computed stub on a constant that holds the example (`stubbed_constant`), or on a group of RSpec's (`stubbed_group`), still keeps `String`.

At d959bbc0 both are untyped too. Five forms keep `String`: `memoized` calls a private method of RSpec, `mutated_by_object` changes every string of the process through ObjectSpace, `extended_any` mixes a module of a computed name into the example, which the printed premise covers, and `written_first` and `copied_first` write a file before the load, as main allows.

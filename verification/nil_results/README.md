# A method whose result can be nil, tested and called again

```bash
SIGFACTORY=<checkout> bundle exec ruby verification/nil_results/called_twice.rb /tmp/twice   # Steep and scarp, 9 s
```

With `infer_types` on, `def note = "a b".split.first` is written `-> String?`, and `note ? note.upcase : ""` is refused: "Type `(::String | nil)` does not have method `upcase`". The code runs, and the method gives the same value each time.

90 callers of nine such methods run in Ruby, and 56 are refused, by Steep 2.1.0 and scarp 0.3.3 alike. It is seven of ten ways to write the caller: a ternary, `note.upcase if note`, `note && note.upcase`, a guard, `nil?`, in a string, and on another object. A local (`word = note`) and `note&.upcase` are quiet. It is eight of the nine methods, and `attr_reader :note` is one of them: its signature is a plain `def`, so the checkers do not take it as a reader.

The checkers keep a test for the second call only where the method is written `%a{pure}`. sigfactory writes that on a model's columns and on some delegates. Two conditions close the form:

- **A result with nil is written `%a{pure}` where that is true**: the method reads an instance variable (an `attr_reader`, `def note = @note`, a memo), or its body calls only what changes nothing. `ChangedReads` then looks for a change between the test and the read, as it does for a column.
- **Elsewhere, a result with nil stays untyped where some caller tests the call and then calls again** on the same receiver. That is right for a method that may give nil the second time, such as `queue.shift`-like bodies: the finding would be true there, but the checker cannot tell the two apart.

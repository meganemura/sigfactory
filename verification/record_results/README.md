# When a hash keeps a type for each key

`def row = { id: 1, name: "a" }` may be typed `{ id: Integer, name: String }` while no code can change the hash under another name, and while the type at each key is one the checker prints whole.

- `changed_cases.rb`: ways to change the hash, or another name of it, and values and keys that the checkers print in other ways, since a change is found by the printed type.
- `value_cases.rb`: values whose printed type may leave a part out, beside a key with no type.
- `right_uses.rb`: right uses of a record, each beside one wrong call that has to stay reported.

The two files of cases are in the form of bin/probe, and need `--env SIGFACTORY_RECORD_RESULTS=1` while the rule has its switch.

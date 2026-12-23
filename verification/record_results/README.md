# A method that ends in a hash with its keys written out, as a record

The rule on paper writes `{ id: Integer, name: String }` for a def whose every exit is a hash literal with the same symbol keys, where each caller only reads a key it has, splats the hash, asks its size, or tests it.

```bash
bundle exec ruby verification/record_results/callers.rb /tmp/desk   # Steep and scarp, 12 s; LOST=1 lists what stays untyped
ruby verification/record_results/splats.rb
bundle exec ruby verification/record_results/keys.rb
```

`callers.rb` has 116 callers in 14 groups, and each runs in Ruby. It compares the method written `untyped` with the method written as the record. Steep 2.1.0 and scarp 0.3.3 say the same. The rule is right for the reads it allows, with these conditions.

1. **Only a key written as a symbol is a read.** `row[key]` with an untyped key gets the type of the record's first key: `Integer` for "ab". A key in a local (`key = :name; row[key]`) is right.
2. **A value that can change needs its own look.** `h[:tags].push(1)`, `h[:more][:y] = 1`, `h[:more].delete(:y)`: six of the seven callers that change a list, a hash, or a record in the record are refused, or read a type that does not hold. (The seventh pushes a String to a list of String.) A key whose value is a list, a hash, a tuple, a record, or an object of the app that such a rule types is untyped, or the reads of `h[:tags]` are held to the same list of places as the result itself.
3. **A nil that the caller tests.** `row[:name].upcase if row[:name]` and `row[:name] if row` are refused, since the checkers forget the test of a method's result before the second call. With `h = row` first, `h[:name].upcase if h[:name]` is quiet, by `[]`, `fetch`, `is_a?`, `case`, `unless`, and a guard. `h[:name].upcase if h.key?(:name)` is refused too. This is not a question of records: `../nil_results/called_twice.rb` has it for every result that can be nil. Until that is settled, a record with a nil in it, or that can be nil itself, stays untyped where a caller calls the method again after a test.
4. **Keys as RBS writes them.** `{ data-id: Integer }` does not parse, and one such line takes the whole signature file away. 34 of 73 symbols fail when they are written `key: `. RBS's own `Record#to_s` writes all but three so that they come back (the three hold `#{`, `#$`, or `#@`). A key that does not come back leaves the method untyped.
5. **The last one counts.** `{ id: 1, id: "ab" }` and `{ "id": 1, id: "ab" }` hold "ab". A record made from the pairs in order has it right.
6. **The hash is a new one at each call.** That is what makes a caller in a file nobody reads harmless: it changes its own hash. It holds only where the exit is the literal itself. `@row = { id: 1 }`, `rows[:a] = { id: 1 }`, and `(h = { id: 1 })` at the end of a def keep the hash, and so does a wrapper such as `memoize :row`. Where a symbol or a string in the texts names the method, the method stays untyped.
7. **The files the checker reads and the files whose reads are looked at are the same.** A template or a Rake file the checker reads is a caller like any other: a write there is refused, or it leaves a wrong type, as in 2.

What needs no condition:

- `**h` hands over a copy in 75 of 75 ways, on Ruby 3.4.10 and 4.0.6: a positional argument, a block, `send`, `new`, `super`, `method_missing`, a method of the core.
- `default=` and `compare_by_identity` are not on the list of reads, and neither changes the read of a symbol key that the hash has.
- Two exits with other types: `{ id: Integer } | { id: String }` and `{ id: Integer | String }` are both quiet and right.
- `h.dig(:name)` and `{ **h }[:name]` are untyped with a record, so allowing them costs nothing.

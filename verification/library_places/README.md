# What Ruby's own methods ask of a value

A parameter that a body only hands to a method of Ruby, as in `def keep(key) = @seen.key?(key)`, needs what that method needs. Ruby's own methods are C, so no contract reads their bodies. This folder calls them instead, and writes what each place takes to `lib/sigfactory/ruby_places.json`, which `lib/sigfactory/library_places.rb` reads.

A row is a claim on the callers: a value without what the row asks for makes the call raise. It is never a type of the value.

## The files

- `candidates.rb` reads the core signatures of the rbs gem and lists the places. A signature is where a claim comes from and never why it holds.
- `samples.rb` holds the receivers and some eighty values, among them objects that answer one conversion alone.
- `conformance.rb` calls each method with each value at each place, with a block and without, each method in a process of its own, and writes which calls came back.
- `rows.rb` joins the candidates with what each Ruby said. A place is kept where every value that came back on some Ruby fits the row. A row that a plain object fits is left out unless it is on the list of places that take any value, which was read by hand from Ruby's sources.

```sh
ruby verification/library_places/candidates.rb > candidates.json          # needs rbs
ruby verification/library_places/conformance.rb candidates.json > rows-4.0.json   # on each Ruby
ruby verification/library_places/rows.rb candidates.json rows-3.4.json rows-4.0.json > lib/sigfactory/ruby_places.json
```

The rows in the repository come from Ruby 3.4.10 and 4.0.6.

## Where a row does not hold

- A definition of the application that may answer the call takes the row out, as it does for every other reading of a call.
- A gem may write a method again on a class below Ruby's, as `ActiveSupport::SafeBuffer` does with `String#+`, and a value typed as a String may be one. Reflect asks the booted application which of the methods something outside Ruby answers, on the class or below it (`core_places` in the facts), and those rows go. With no booted application, no row stands.
- The methods that end the process, write files, or sleep are not called (`UNSAFE` in `samples.rb`) and have no row but the ones read by hand.
- The values are a sample. A value that is not on the list and comes back where the row says it cannot would make the row too narrow; `rows.rb` therefore widens a row to every conversion that Ruby tries at that place on some value.

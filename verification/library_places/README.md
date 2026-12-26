# What Ruby's own methods ask of a value

A parameter that a body only hands to a method of Ruby, as in `def keep(key) = @seen.key?(key)`, needs what that method needs. Ruby's own methods are C, so no contract reads their bodies. This folder calls them instead, and writes what each place takes to `lib/sigfactory/ruby_places.json`, which `lib/sigfactory/library_places.rb` reads.

A row is a claim on the callers: a value without what the row asks for makes the call raise. It is never a type of the value.

## The files

- `candidates.rb` reads the core signatures of the rbs gem and lists the places. A signature is where a claim comes from and never why it holds.
- `samples.rb` holds the receivers and some 270 values, among them objects that answer one conversion alone, texts and symbols that name something (a date, a signal, a place to seek from), numbers that answer `coerce`, and proxies that answer everything.
- `conformance.rb` calls each method with each value at each place, with a block and without, and with every other argument at values that may end the call early (nil, a place past the end, an empty text), each method in a process of its own. A value on which a call does not end counts as one that the place takes. It writes which calls came back, by the shape of the call: how many arguments, and whether a block.
- `rows.rb` joins the candidates with what each Ruby said. A place is kept where every value that came back on some Ruby fits the row. A row names the shapes of the call it was seen with, and shapes that ask for different things get a row each: `5.upto(value)` with no block gives an Enumerator and reads nothing, and `text.rindex(part, at)` returns before it reads `part` where `at` is outside the text. A row that a plain object fits is left out unless it is on the list of places that take any value, which was read by hand from Ruby's sources.

```sh
ruby verification/library_places/candidates.rb > candidates.json          # needs rbs
ruby verification/library_places/conformance.rb candidates.json > rows-4.0.json   # on each Ruby
ruby verification/library_places/rows.rb candidates.json rows-4.0.json rows-4.1.json > lib/sigfactory/ruby_places.json
```

The rows in the repository come from Ruby 3.4.10 and 4.0.6, and hold in an application on 3.4, 4.0, or 4.1 alone: `sleep(nil)` raised before 3.3 and does not since.
On 2026-12-26, with one list of candidates on one machine, 4.0.10 and 4.1.0 gave every row that 3.4.10 and 4.0.6 gave, and two more for `IO.readlines`, so 4.1 was added with no change of a row.
That run also gave rows for `Time` and `IO` that the repository does not hold, with the older Rubies too. They are left out until someone reviews them.

## Where a row does not hold

- A call with a splat or a keyword has no row, since `Integer(value, exception: false)` takes a nil.
- A call that may not run, or whose failure the body rescues, asks nothing.
- A value that answers through `respond_to_missing?` runs, and the type refuses it. A caller that is seen to give one takes the type away, as for every other interface.
- A definition of the application that may answer the call takes the row out, as it does for every other reading of a call.
- A gem may write a method again on a class below Ruby's, as `ActiveSupport::SafeBuffer` does with `String#+`, and a value typed as a String may be one. Reflect asks the booted application which of the methods something outside Ruby answers, on the class or below it (`core_places` in the facts), and those rows go. With no booted application, no row stands.
- The methods that end the process, write files, or sleep are not called (`UNSAFE` in `samples.rb`) and have no row but the ones read by hand.
- What a place needs may hang on another argument. `io.ioctl(command, value)` takes a number, true, false, or nil for some commands, so that place has no row (`NONE` in `rows.rb`).
- The values are a sample. A value that is not on the list and comes back where the row says it cannot would make the row too narrow; `rows.rb` therefore widens a row to every conversion that Ruby tries at that place on some value.

# May an instance variable keep its type where the app reads objects back from YAML or Marshal?

## What is unsure

A loader that builds any object writes its instance variables without running a method of the class.

```ruby
class Order
  def initialize = @quantity = 1
  def quantity = @quantity
end

YAML.load_stream(File.read(path)) # may hold `!ruby/object:Order { quantity: "one" }`
```

Every write in the code gives `@quantity` an Integer, and one line of data can give it a String.
The goals say that a written type is true of every value the code can hold there.
They do not say whether data that no code of the app wrote counts as such a value.

## What the code does now

It counts. One call that may build an object of the app's classes leaves every instance variable of the app `untyped` (`Loaders`, `Outline.variable_sets`, `Workspace.set_writes`).
`YAML.safe_load`, and a call whose permitted classes name none of the app's, do not count.
There is no premise and no setting for it.

A cookie or a session that Rails reads with Marshal is not counted: `cookies_serializer = :marshal` and `:hybrid` load objects in Rails' own code, which this rule does not read.
CodeTriage uses `:hybrid`. The two cases should end with one answer.

## Size

Measured on Lobsters, on 2026-12-23, by a run without the one line that loads (`YAML.load_stream` in `lib/tasks/migrate.rake`), in variables outside view classes, of 231:

- with that line: 0 have a type.
- without it: 49 have a type, and 73 with `SIGFACTORY_WRITE_REACH=1`, `SIGFACTORY_RESPONSE_BLOCKS=1`, and `SIGFACTORY_MODULE_VARIABLES=1`.

Campfire, Writebook, and CodeTriage have no such line.

## What would settle it

- Which classes a load can build. The file behind that line, `dump.yml`, is written by another task of the same Rake file, from plain hashes of columns. A rule that follows a file from the code that writes it to the code that loads it would show that no object is in it, as long as nothing else writes the file.
- Two counterexamples show that a premise on the variables alone is not enough. A loaded object may be of any class, so a value read from it can answer `to_s` or `[]` with a method of the app's that expects another state. A type of a method's result that stands on such a variable falls with it.
- Or a decision on the goals: whether a type speaks of data that comes from outside the code.

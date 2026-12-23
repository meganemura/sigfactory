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

Measured on Lobsters, in variables outside view classes, of 231. The one `YAML.load_stream(file)` in `lib/tasks/migrate.rake` is read as a call that may build an object of any class, so it sets "writes any instance variable" and leaves every variable `untyped`:

- with that line: 0 have a type.
- without it: 81 have a type (73 on 2026-12-23 before later work; 49 before the rule of [which objects a write can land on](../research/2026-12/23-variable-writes.md)).

So one line holds 81 places. Campfire, Writebook, and CodeTriage have no such line.

## What would settle it

- Which classes a load can build. The file behind that line, `dump.yml`, is written by another task of the same Rake file. A rule that follows a file from the code that writes it to the code that loads it could bound what the load builds. On Lobsters this does not settle it: the writer dumps each column value raw (`column_names.sort.map { |cn| [cn, r[cn]] }.to_h`), and `User` has a `typed_store :settings` column, whose value is not a plain scalar. So the file cannot be shown to hold only plain values, and the dump of a serialized or typed column can carry an object. A sound rule would also have to read every dumped column's type. This is why the plain-values argument does not hold even for this one app.
- Two counterexamples show that a premise on the variables alone is not enough. A loaded object may be of any class, so a value read from it can answer `to_s` or `[]` with a method of the app's that expects another state. A type of a method's result that stands on such a variable falls with it.
- Or a decision on the goals: whether a type speaks of data that comes from outside the code.

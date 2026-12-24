# May an instance variable keep its type where Rails or the app reads objects back with Marshal?

## What is unsure

A loader that builds any object writes its instance variables without running a method of the class.

```ruby
class Order
  def initialize = @quantity = 1
  def quantity = @quantity
end

Marshal.load(File.binread(path)) # may hold an Order whose @quantity is "one"
```

Every write in the code gives `@quantity` an Integer, and one line of data can give it a String.
The goals say that a written type is true of every value the code can hold there.
They do not say whether data that no code of the app wrote counts as such a value.

## What the code does now

It counts. One call that may build an object of the app's classes leaves every instance variable of the app `untyped` (`Loaders`, `Outline.variable_sets`, `Workspace.set_writes`).
`YAML.safe_load`, and a call whose permitted classes name none of the app's, do not count.
There is no premise and no setting for it.

For YAML this is decided, and stays so: a file that holds objects is a use of YAML that Psych documents, so sigfactory never takes it that a file holds none.
Where such a load holds the variables back, `sigfactory untyped` and `sigfactory untyped --roots` name the load that builds no class it is not given, as `YAML.safe_load_stream` for `YAML.load_stream` (`Loaders.safer`), and the types are there once the line is changed.
Marshal has no such load. Its data would have to be written in another form first, so sigfactory gives no advice there.

A cookie or a session that Rails reads with Marshal is not counted: `cookies_serializer = :marshal` and `:hybrid` load objects in Rails' own code, which this rule does not read.
CodeTriage uses `:hybrid`. The two cases should end with one answer.

## Size

None of the four target applications calls `Marshal.load`. The size of such a line is known from YAML. Measured on Lobsters, on 2026-12-23, by a run without the one line that loads (`YAML.load_stream` in `lib/tasks/migrate.rake`), in variables outside view classes, of 231:

- with that line: 0 have a type.
- without it: 73 have a type (49 before the rule of [which objects a write can land on](../research/2026-12/23-variable-writes.md)).

Campfire, Writebook, and CodeTriage have no such line.

## What was tried

A loaded object matters only where a method of the app runs on it.
So the rule could keep the types where nothing calls such a method: Psych and Active Record ask a value a fixed list of names, and the app's methods of other names would never run on it.

The list has no end.
A load may build an object of a library's class too, and some of those call a method by a name that they hold in an instance variable.
Active Support's deprecation proxy does `@instance.__send__(@method)`, and the loader fills both variables from the file.
No such file has been seen, and nothing in the code excludes one.

## What would settle it

- Which classes a load can build. The file behind that line, `dump.yml`, is written by another task of the same Rake file, from plain hashes of columns. A rule that follows a file from the code that writes it to the code that loads it would show that no object is in it, as long as nothing else writes the file.
- Two counterexamples show that a premise on the variables alone is not enough. A loaded object may be of any class, so a value read from it can answer `to_s` or `[]` with a method of the app's that expects another state. A type of a method's result that stands on such a variable falls with it.
- Or a decision on the goals: whether a type speaks of data that comes from outside the code.

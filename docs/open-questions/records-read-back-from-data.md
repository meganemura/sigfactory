# Does the type of a column hold for a record that a loader reads back?

## What is unsure

sigfactory writes the type of a column from the schema: a `string` column that may be null reads as `String?`.
That is true of a record that Active Record built from a row or from `new`, since the attribute is cast on the way in.
A loader that builds any object fills a record's state without that cast.

```ruby
user = YAML.unsafe_load(File.read(path)) # a User written with to_yaml, and edited by hand
user.username # => 5
```

The goals say that a written type is true of every value the code can hold there.
[The question on instance variables](objects-read-back-from-data.md) is the same question for variables, and there the code takes the safe side.
For columns it does not, so the two cases have two answers today.

## What the code does now

One call that may build an object of the application's classes leaves every instance variable of the application `untyped`.
The same call takes no type of a column, an association, or an enum away.
Nothing says so: `sigfactory assumed` does not list it as something taken for granted.

We change nothing for it until the question is answered. The safe side in full, no typed column in an application with such a load, would take the larger part of the types of that application away for a file that nobody has seen.

## Size

Of the four target applications, Lobsters has one such line (`YAML.load_stream` in `lib/tasks/migrate.rake`). Campfire, Writebook, and CodeTriage have none, and none calls `Marshal.load`.
On Lobsters the line holds 90 instance variables. The types that would fall with a strict answer are those of every reader that Rails makes for its models; that number is not measured.
The case was run on a small program on 2026-12-24: the reader of a loaded `User` gave an Integer where the signature says `String?`.

## Decision of 2026-12-24

The owner decided that sigfactory takes no premise about loaded data: an object that a loader built counts as a value the code can hold.
That answers the question for instance variables, which stay `untyped` behind such a load.
It does not yet change the code for columns: a load of this kind should take the types of the models' readers too, and today it does not.
Until that is built, this page stays open, and the types of columns in an application with such a load rest on something that `sigfactory assumed` does not list.

Our measurements of Lobsters run on a copy in which the one line that loads is changed to a load that builds only the classes it is given, so the gap does not show in them.

## What would settle it

- A decision on the goals: whether a type speaks of an object that a loader built from data behind the class's own methods. The answer is one for variables and columns.
  - If such objects count, a load of this kind takes the types of the models' readers too, and `sigfactory untyped` names the line for them as it does for variables.
  - If they do not, the variables behind such a line can keep their types, and the premise is listed by `sigfactory assumed` with the places that stand on it.
- Until then, `sigfactory assumed` should say that the types of columns take it that no record is read back from data, where the application has such a load.

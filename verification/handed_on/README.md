# A parameter that a method hands on

A rule on paper: where every way through a method hands a parameter on unchanged, the parameter gets the type its callee declares at that place. `def self.generate!(scope:) = create!(scope: scope)` takes what `create!` takes. The type is a demand on the callers. It does not say what the value is.

`places.rb` holds 54 ways to hand a parameter on. For each one it asks the checker what it wants at the place, as the rule does, with the parameter typed as a class that nothing accepts. Then it gives the parameter that type and passes 20 values, each to the method and each to the same call written out.

```bash
CHECKER=scarp bundle exec ruby verification/handed_on/places.rb FOLDER
```

26 ways get a type, and for each of them the checker refuses the same values in both forms, with no line inside the body. 28 get none: a list, a hash, or a record around the value, overloads, a generic, an alias, a receiver of two classes. Steep and scarp print the same table.

## What the rule still needs

1. **The default is a caller, and no checker reads it.** With `create!: (scope: ::String)`, `def generate!(scope: nil) = create!(scope: scope)` gets `?scope: ::String`. Neither Steep nor scarp compares a default with the declared type, so the check says nothing, and `generate!` hands on nil. Condition: a default counts as one more caller. A literal has to be of the type, and any other default leaves the parameter untyped.
2. **A type taken away takes along those that were read from it.** `a(x) = b(x)`, `b(x) = create!(scope: x)`: `a` has its type from `b`. If a caller takes the type of `b` away, `b` declares `untyped` again. Condition: the checker is asked again after each round, until no type changes. The class used for asking is never an answer: with both asked at once, `b` wants that class.
3. **nil is not let through.** `Interfaces::LET` lets nil pass where a caller may pass it. That is right for an interface, whose body then reads the parameter untyped. Here the callee refuses nil. Condition: a caller that passes `T | nil` takes the type away, unless the declared type has nil.
4. **RBS's own signatures ask for more than Ruby does.** Each of these runs, and each is refused:

   | call | declared | runs with |
   | --- | --- | --- |
   | `YAML.load(x)` | `::String` | a StringIO or a File |
   | `URI.encode_www_form_component(x)` | `::String` | `:a`, 3 |
   | `Random.new(x)` | `::Integer` | 1.5 |
   | `Time.parse(x)`, `Date.parse(x)` | `::String` | an object with `to_str` |

   In an app the callers have the last word, so a right call takes the type away. The callers of a gem's public method are not there to read, and `def self.read(source) = YAML.load(source)` would be written as taking a String alone. Condition: in a plain project, a public method gets such a type only from the project's own signature files.

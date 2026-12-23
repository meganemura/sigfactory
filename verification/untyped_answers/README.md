# What a call by a common name gives, whoever answers it

`x.present?` gives true or false with nothing known of `x`, and `x.to_s` a String. A method that ends with such a call needs no type of its receiver. This folder holds what was read to say so, and writes it to `lib/sigfactory/untyped_answers.json`, which `lib/sigfactory/untyped_answers.rb` reads.

The names are `UntypedAnswers::GIVES`: the questions that every object answers (`nil?`, `==`, `is_a?`, `present?`, ...), the questions of lists, texts, and numbers (`empty?`, `include?`, `>`, ...), `to_s`, and `to_i`.

## Why a type holds

A name has its type in one application where each body that may answer it there gives that type whenever it returns. The proof is by induction on the calls that returned: a body shows the type where each of its ends is a literal of it, a `super`, a raise, or a call by a name of the same list, which returned first. Every other body is looked up:

- The text of each file of the application's gems and of Ruby's own library is read when sigfactory reads the application. A body that does not show the type counts against its name, unless its digest is recorded here.
- `review.rb` holds what was read in each such body: `type` where it gives the type all the same, `nil` where it gives the type or nil, and `apart` where it gives something else on an object that an application does not ask these names.
- Ruby's methods in C have no text, so `native.rb` calls each one on objects of its owner. That is observation and no proof. A method that it did not call counts against its name.
- The application's own texts are read in the same way on every run, with every way a method can get a name: `define_method`, `alias`, `Struct.new`, `delegate`, code in a string, and a name that code computes.

A body that may give nil makes the type `bool?`. `Module#<` and `Gem::Requirement#==` are such bodies.

## What is taken for granted

An application loads far more libraries than its values come from. A body of Ruby's core or of Rails counts always, and one of another library counts where the application's text names that library or the class. For the rest, `sigfactory assumed` prints one sentence for each name that stands on it, and `Sigfactory.does_not_hold` with that sentence makes every body count. [The open question](../../docs/open-questions/objects-of-unnamed-libraries.md) says what would settle it.

The types hold in body inference alone. `sigfactory check` reads such a call as untyped, so no finding stands on one.

## Run it again

```sh
ruby verification/untyped_answers/native.rb > native-3.4.json      # on each Ruby
ruby verification/untyped_answers/bodies.rb native-3.4.json native-4.0.json -- FOLDER...
```

A folder is a gem's, or Ruby's own library. The second command prints each body of Rails or Ruby that no one has read, and each reviewed name that no folder holds. Read the body before you add it to `review.rb`: a review speaks of every body of its name and owner, and its digests are taken from the folders. A digest that the file already holds stays, so a new version of a gem is added by its folder alone.

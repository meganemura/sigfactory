# Environment reader

`Rails.env` gives an `ActiveSupport::EnvironmentInquirer`, a `String` that answers `development?`, `test?`, `production?`, and `local?` with true or false.
A question about an environment of the application's own, such as `Rails.env.staging?`, is answered by `method_missing`. The gem declares each one that a file which names `Rails.env` asks, with no type, so the checker does not refuse it.

## What it stands on

- `Rails.env` and `Rails.env=` are the only methods that write `@_env`, and both make the inquirer.
- `initialize` keeps the answer to each of the four questions, each a comparison.
- The booted application answers `String#==`, `String#in?`, and `Array#include?`, which those comparisons call, with Ruby's own methods and the `in?` of Active Support.
- The booted application's environment is an object of that class, with no method of its own and no module between its classes and `String` (`rails_environment` of `Reflect::EXPANSIONS`).

## Why it is right

`EnvironmentReader.lean` models the object for any name. `a_question_compares_the_names` says that a kept answer and one of `method_missing` are the same comparison, and `local_holds_for_two` which names are local.

## Where the type goes

- A file of the app writes `@_env`, or a variable that a question reads, on such an object.
- A file puts another `env` on `Rails`, or another question on the class or on one object.
- A file names `EnvironmentInquirer`, since it may put another class there, or a file puts another `new` on a class.
- A file defines `==`, `in?`, or `include?` on `String`, `Array`, or a class or module that may stand above them.

A file that only spells `:env`, as an option does, keeps the type.

`Rails.env = "preview"` keeps the type: that writer makes an inquirer of whatever it is given.

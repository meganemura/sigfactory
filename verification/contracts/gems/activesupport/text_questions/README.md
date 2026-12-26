# Text questions

`"draft".inquiry` gives an `ActiveSupport::StringInquirer`, a `String` that answers any name that ends with `?`: `draft?` is true, and `paid?` is false.
No class holds those names, so the gem declares each question that the checked files ask of any value, where one of them names `inquiry` or `StringInquirer`.

## What it stands on

- `String#inquiry` makes the inquirer of the text.
- `method_missing` compares the text with the name, without its last character, and gives that comparison. It reads no argument and no block.
- The inquirer's class has no public method and no module before `String` in the booted application (`text_inquirer` of `Reflect::EXPANSIONS`).
- The booted application answers `String#==` and `Symbol#[]` with Ruby's own methods.

## Why it is right

`TextQuestions.lean` models the answer for any text and question: it is the comparison of the two, a truth value.

A name that `String`, `Object`, `Kernel`, or a module above them has, such as `empty?` or `blank?`, never reaches `method_missing`. The gem declares no such name here, so the type of the method that answers stays.

## Where the type goes

- A file of the app puts another `inquiry` on `String`, or another `==` on it.
- A file puts another `new` on the inquirer.
- A file defines the question itself on `String` or on the inquirer.

Where the app leaves `String#inquiry` with no type, the questions have none either (`where_typed:`).

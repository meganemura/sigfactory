# May a value with no type be an object of a library that the application never names?

## What is unsure

`x.present?` has the type `bool` on a value with no type, where no body that may answer it gives anything else.
An application loads hundreds of gems, and some give another kind of value by a common name: `Vips::Image#==` gives an image, and `Parslet::Atoms::DSL#present?` a parser.
An object of such a class can only reach the application's code through a library, and nothing shows yet that it never does.

## What the code does now

A body of Ruby's core or of Rails counts always.
A body of another library counts where a text of the application names the library or the class, and for a tool, such as Bundler or RuboCop, only where it names the class (`AnswerTypes::TOOLS` in `lib/sigfactory/answer_types.rb`).
For the rest it is a premise with a name: `sigfactory assumed` prints it for each name that stands on it, and `Sigfactory.does_not_hold` takes those types away.

## Size

At 2026-12-23, 33 of the 34 names have a type in Writebook and in CodeTriage, and 25 in Lobsters.
With every body counted, no name keeps its type in any of the three, so each of these types stands on the premise.

## What would settle it

A value of an unnamed library that reaches a call with no typed receiver in an application, seen with sigtap or by hand, would refuse the premise.
A walk over the library's public methods that shows which classes a caller can get from the names the application uses would prove it.

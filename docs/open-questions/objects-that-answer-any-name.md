# Does an object that answers every name it is sent count against `to_i` and the questions of lists?

## What is unsure

An object with a `method_missing` that takes any name, as `Jbuilder` and `Nokogiri::XML::Builder` do, may give anything for `builder.empty?` or `builder.to_i`.

## What the code does now

A `method_missing` of the application takes the type of each name away that not every object has (`AnswerTypes.of`).
One of a library was read by hand: where it raises for the names of the list it counts for nothing, and where it does answer them it is recorded as `apart` (`verification/untyped_answers/review.rb`), which counts only where the application names the class.

## Size

At 2026-12-23, `APART` in `review.rb` lists the bodies, 24 of them a `method_missing`.
The four applications were not searched for a call of a listed name on such an object.

## What would settle it

A call of one of the names on such an object in an application's code.
Then the body counts wherever the application names its library.

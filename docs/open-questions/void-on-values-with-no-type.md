# May an action be `-> void` where a value with no type is asked for a method of the action's name?

## What is unsure

`-> void` says that no call by name reads the value.
A call such as `leafable&.destroy`, where nothing shows what `leafable` is, could run `BooksController#destroy` if that value were a controller.

## What the code does now

`VoidResults#places` (`lib/sigfactory/void_results.rb`) leaves such a call out for an action alone.
The value of the call is `untyped` with either type of the action, so no wrong type and no line of the check follows.
In a run where the receiver has a type, the call is read again, and an action that its value is read of stays `untyped`.
A call with no receiver, `super`, and a name that a call takes for a method count as before.
A method that is no action keeps the strict reading: any call of its name counts.

## Size

At 2026-12-23, `void` stands on 17 more methods of Writebook, 25 of Lobsters, and 1 of CodeTriage with the change that brought this reading, most of them actions named `index` or `destroy`. The lines of the check stayed the same on all three.

## What would settle it

A proof that no controller reaches a value with no type, or an application where one does and the action's value is read there.

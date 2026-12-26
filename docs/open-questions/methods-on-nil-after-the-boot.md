# May a library give nil a method after the app has booted?

## What is unsure

`current_user.name` raises where `current_user` is nil, so where it returns, its value is what the user's class gives.
That holds only while nil has no method `name`.
A library file that the boot did not load may define one on `NilClass`, `Object`, or `Kernel` when something requires it later.

## What the code does now

`lib/sigfactory/nil_calls.rb` asks the booted app for every method that nil answers (`Facts#nil_answers`), the signatures for every one they declare, and the app's own texts for every definition that may reach nil.
It takes for granted that no library adds one after the boot.
A plain project has no boot to ask, so the rule is off there and such a call stays untyped.

## Size

Not measured: no file of the target applications' bundles was read for such a definition.
On the four target applications, 15 method results, one instance variable, and one parameter's interface stand on the rule.

## What would settle it

A reading of each file of the bundle that the boot left out, as `library_calls` reads them for calls: a definition there on one of nil's classes takes the name away.
The same reading over the gems that a lock names would let a plain project use the rule.

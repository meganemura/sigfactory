# Which premises may a type stand on that is read from the bodies of libraries?

## What is unsure

The checker stops at a call of a method that no signature types, and most methods of most gems have none.
Their bodies are there, and the booted application says which body answers each name, so a type can be read from them (`lib/sigfactory/reading.rb`).
A body shows what it gives only while nothing changes it from outside the texts that are read.
These changes no text shows, and the reading takes for granted that none of them happens:

- A write of an instance variable by a computed name, on an object that no text shows, lands on one of the application's own variables that is read here.
- A constant is given another value after the boot, by `const_set` or `remove_const` with a computed name.
- `allocate` is called on a class by code outside the texts, such as a compiled file, so an object exists that never ran `initialize`.
- A library builds an object from data (Marshal, YAML) whose variables hold what no text writes into them. Where the application's own text has such a load, no variable is read.
- An object gets a method of its own, or a module, after the boot and by a text of a library. One that a living object got while the application booted is read.
- A module that a script includes at its top, and that the booted application does not hold, gives the classes no method of their own from its `included` hook.
- A `method_missing` runs the block of a call that is named like one of Ruby's iterators on another object than the caller's self.

## What the code does now

The reading runs with `Sigfactory.infer_types = true`, in an application that sigfactory boots.
It reads a method of a library with nothing known of what a call passes, so its type holds for every caller, and it reads a method of the application once the rounds have settled what they can.
Everything that a text does not settle is unknown, and one unknown value leaves the whole result untyped: no way through a body is dropped as one that no run takes.
What the application's own texts run after the boot counts wherever it may land: a definition or a module that goes into a class in which Ruby looks on the value (`lib/sigfactory/reading/late.rb`), a helper given to the views, and a variable that a library writes by a name which the application spells.
A record that `new` makes has no row yet, so nothing is read from it.
A method that another rule holds back is held back here too.
A type that brings a new line of the check is withdrawn.

## What would settle it

A count, over the texts of the gems that the measured applications use, of the places where each premise fails, and a reading that keeps the types away there, as is done for a write by a computed name that a text does show.

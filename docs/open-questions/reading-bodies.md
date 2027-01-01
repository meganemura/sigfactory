# Which premises may a type stand on that is read from the bodies of libraries?

## What is unsure

The checker stops at a call of a method that no signature types, and most methods of most gems have none.
Their bodies are there, and the booted application says which body answers each name, so a type can be read from them (`lib/sigfactory/reading.rb`).
A body shows what it gives only while nothing changes it from outside the texts that are read.
These changes no text shows, and the reading takes for granted that none of them happens.
`Sigfactory::Reading::Premises` holds the sentence of each, `sigfactory assumed` prints it with the number of types and calls that may stand on it, and `Sigfactory.does_not_hold` with the sentence takes those types away:

- A library writes an instance variable by a computed name, on an object that its text does not show. Where the text shows how the name starts, as `"@current_#{scope}"` does in Devise's test helpers, the write counts for each variable that starts so.
- A constant is given another value after the boot, by `const_set` or `remove_const` with a computed name.
- A library calls `allocate` on a class that its text does not show, so an object exists that never ran `initialize`. Active Record does so for each record that a query loads, and Action Cable for the connection of a test, so a variable of theirs keeps its nil.
- A library builds an object from data (Marshal, YAML) whose variables hold what no text writes into them. Where the application's own text has such a load, no variable is read.
- An object gets a method of its own, or a module, after the boot and by a text of a library. One that a living object got while the application booted is read.
- A module that a script includes at its top, and that the booted application does not hold, gives the classes no method of their own from its `included` hook.
- A `method_missing` runs the block of a call that is named like one of Ruby's iterators on another object than the caller's self.

A library in C or Rust writes variables that no Ruby text shows, and it may build an object without `initialize`.
Its compiled file holds the names of the variables and the classes as strings, so no premise is needed for them (`lib/sigfactory/reading/compiled.rb`).
A file that makes such a name counts for every variable of its gem's classes.
A compiled file that writes on an object of a class that it does not name, and that its gem does not define, is not seen.

A constant of a library is read from the one plain line of its file that writes it: a literal, another constant, and arithmetic or `freeze` on them (`lib/sigfactory/reading/constants.rb`).
The class of the value that the booted application holds must agree.
Three ways to another value are not seen, and are taken for granted: a string of code that writes the constant with its name in parts, a file that a method loads later and that writes it again, and a method that code gives later to the object the constant holds.
A constant that a text of the application names, in a write, a string, or a symbol, is not known, and neither is one whose line stands under a condition or calls a method, since `ENV["LIMIT"]` gives another value in another place.

## Where each could fail

The places in the texts that a booted application has loaded, its gems and Ruby's library, on 2026-12-25, with what a look at each found.

| Premise | CodeTriage | Campfire | Writebook | Lobsters | What they do |
| --- | --- | --- | --- | --- | --- |
| A computed variable name on an object that the text does not show | 12 | 10 | 9 | 9 | Psych and YARD restore or copy an object, Rails' fixtures and Minitest write on the test, Mail on its own message. One in CodeTriage, Devise's, writes nil on a controller: it counts now. |
| A constant with a computed name, in a method | 42 | 33 | 29 | 40 | Libraries that make a class of their own, the autoloader, and `stub_const` in a test. |
| `allocate` on a class that the text does not show | 17 | 18 | 18 | 21 | 13 in Psych, which the fourth premise covers. Active Record's and Action Cable's count now. The others copy an error or read where a method is written. |
| A loader that may build any object, in a library | 64 | 53 | 54 | 60 | Caches, queues, and the libraries that read YAML files of their own. |
| A method or a module for one object, in a method | 124 | 78 | 77 | 104 | Most are `base.extend` in an `included` hook, which the boot ran. The rest add names to a file, a logger, or a driver, and `travel_to` puts another `now` on Time, which gives a Time too. |
| A script that includes a module that the application does not hold | 0 | 0 | 0 | 0 | |
| A `method_missing` that runs a block on another object, or whose text is not read | 9 | 7 | 7 | 8 | Nokogiri's builder is the only one that runs it on another object where an application could call it with a block. |

One place was found where a type that was written was wrong: Capybara extends its Selenium driver with a module written inside the class, `Driver::ChromeDriver`, once it knows the browser, and the `reset!` of that module gives another value than the one of the class.
The reader now joins the body of each module that is written inside a class and that nothing has yet with the body of the class.
No other place was found. A look at a text is no proof, so the premises stay premises.

## What the code does now

The reading runs with `Sigfactory.infer_types = true`, in an application that sigfactory boots.
It reads a method of a library with nothing known of what a call passes, so its type holds for every caller, and it reads a method of the application once the rounds have settled what they can.
Everything that a text does not settle is unknown, and one unknown value leaves the whole result untyped: no way through a body is dropped as one that no run takes.
What the application's own texts run after the boot counts wherever it may land: a definition or a module that goes into a class in which Ruby looks on the value (`lib/sigfactory/reading/late.rb`), a helper given to the views, and a variable that a library writes by a name which the application spells.
A record that `new` makes has no row yet, so nothing is read from it.
A method that another rule holds back is held back here too.
A type that brings a new line of the check is withdrawn.

## What would settle it

A reading that keeps the types away where a text shows that a premise may fail, as is done for a write by a computed name that a text does show, and a proof that no other place reaches the objects of the application.

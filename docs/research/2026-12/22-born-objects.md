# Where the value of an instance variable comes from

The entry on [effects](22-shown-effects.md) closes the writes of a variable: a write needs its object and its key.
A read can also meet a value that no write made: the variable was never written on that object, or the object came with it.
This entry names the ways an object of a class comes to be, proves in Lean what a rule may say of a read once it has shown which of them happen, and holds the model to Ruby.

The result: for a type that allows nil only the values count, the ones written and the ones a loader brings.
For a type with no nil every birth counts too, and one of them has no condition on main: a method of a superclass outside the texts that builds an object of the receiver's class without `new`.
A list of such methods is not the answer. The condition is on the ancestors of the class.

## The statement

`verification/lean/BornObjects.lean` has eight events for the variable of the objects of one class:

| Event | In Ruby | What other code can then read |
| --- | --- | --- |
| `new` | `new` makes the object and enters `initialize` | nothing: no other code has the object |
| `init` | the write of `initialize` | the value |
| `escape` | `initialize` hands the object on, ends, or raises before its write, or another `initialize` runs | nothing is set |
| `write` | a write on an object other code has | the value |
| `copy` | `dup`, `clone` | what the old object holds |
| `alloc` | `allocate`, a `new` of the class's own, a method of an ancestor that builds without `new` | nothing is set |
| `revive` | a loader builds the object from data | what the data says, or nothing |
| `unset` | `remove_instance_variable` | nothing is set |

One theorem, `kept`, carries both types: where every event leaves a value as a property `P` says, every object other code can read holds a value as `P` says.

- `within`: for a type that allows nil, `P` is "a value of the type, or nothing". Only `init`, `write`, and `revive` with a value ask anything. How the object came to be does not count.
- `filled`: for a type with no nil, `P` is "a value of the type". Then `escape`, `alloc`, `unset`, and `revive` cannot happen at all, and the file has one list of events for each that ends in a read of nil. A copy asks nothing in either case.
- `filled_of_unreached`: a birth by `allocate` is an effect on the class, with the class as the object and the name as the key, so the theorem of `HeldObjects` closes it: where no body that has the class gives a name that allocates, the type with no nil stands on the other events.

`within`, `filled`, and `kept` depend on `propext` and `Quot.sound`, and on no other axiom.

## Held to Ruby

`verification/lean/born_objects_test.rb` runs every list of up to four events on two objects of a real class: 346,200 lists.
`new` calls the class's `new` in a fiber and `initialize` stops before its write, so no other code has the object until the next event for it; `revive` is `Marshal.load` of bytes written by hand, as data from another program is.
What a read meets in Ruby 3.4.10 equals what the model says on every list. On the 111,150 lists where every value is of the type no read meets another value, and on the 4,680 where every event is one `filled` allows no read meets nil.
For each event `filled` leaves out, the test finds a list where it is the one such event and a read meets nil.
3,992 guards hand a sample of the lists to Lean, so the model the test reads a second time is the one the proofs are about.
With the second reading changed so that a copy holds nothing, 8,312 lists disagree; with Lean's `alloc` changed to fill the variable, the proofs no longer compile.

The test's boundary is one class under `Object`, one variable, and two objects. Which calls of a library stand for `alloc` and `revive` is the next section.

## The events in CRuby, and what main asks

Sections A6 to A8 of `verification/shown_effects/writers.md` are the births found in CRuby 3.4.5: 47 rows, each with a snippet that ran. Three of them are about a variable of a class itself (A.55, A.56, A.83), where the class is the object and a subclass or a copy of it is the birth, and one runs `initialize` again on a live object (A.78), which is a write.

| Event | Rows | What decides it | What main asks (19b3af3b) |
| --- | --- | --- | --- |
| `copy` | `dup`, `clone`, `exception(message)`, `raise error, "message"`, `Hash#merge`, `Set#+`, `Enumerator#each` with an argument, the copies a Ractor makes (A.45, A.49 to A.54, A.57 to A.59) | nothing: the copy holds what the old object holds, or a clone of it | nothing, which is right |
| a body that runs on the copy | a def of `initialize_copy`, `initialize_dup`, `initialize_clone` (A.46 to A.48) | a body of the class like any other: its writes are writes | read as defs of the class |
| `revive` | `Marshal.load`, `YAML.unsafe_load`, `json_create`, `PStore` (A.60 to A.69) | the data, which no text of the app holds | the names of the loaders and of their hooks in the texts (`LOADERS`, `HOOKS`); a library that revives by itself, as `PStore` or a cache store does, names none |
| `alloc`, by the class | `allocate`, a `new` of the class's own (A.70 to A.72) | an effect on the class: a body that has the class and gives the name | the word `allocate` anywhere, with the class it is on where the text shows it (`bypass?`) |
| `alloc`, by an ancestor | `Time.at`, `Time#getlocal`, `Date.today`, `Date#+`, `Array.[]`, `Hash.[]`, `String#encode`, `Thread.start`, `DateTime.new` (A.84 to A.90, A.97) | the ancestors of the class | nothing: three of these are confirmed as wrong types with body inference on |
| `escape` | another `initialize` answers (A.73 to A.77), an early return or a raise (A.79, A.80), self read or handed on before the write (A.81, A.82) | which `initialize` runs, and its flow | the flow of `initialize` and the calls that can change which one answers |

For the row main has no question for, the condition is on the ancestors, and it needs no list of methods:

> A type with no nil from `initialize` stands only for a class whose every ancestor outside the texts builds an object of the receiver's class by `new` or by a copy alone.

For `Object`, `Kernel`, `Comparable`, and `Enumerable` this is read from the source: `object.c` allocates an object of the receiver's class in `dup` (line 633) and `clone` (line 566) alone, `Class#new` is the one other entry (line 4567), `compar.c` allocates nothing, and `enum.c` allocates only an `Enumerator`.
`Exception` reads the same way in `error.c`: `Exception.exception` is `new` (line 3602) and `exception(message)` is a clone (A.49), and the lines that allocate without `new` name `NameError`, `NoMethodError`, and `KeyError` themselves, never the receiver's class.
`Time`, `Date`, `DateTime`, `Array`, `Hash`, `String`, and `Thread` do not hold it, by the rows above.
Any other ancestor, a class of Ruby's or of a gem, holds it only with its own reviewed claim. A gem's class written in Ruby can be read with the same statement as the app's: its bodies have the class through `self.class`, so the question is whether one of them gives a name that allocates, as Active Record's `instantiate` does.

A loader is the other event no reading of the app closes. An object a cache or a session store revives holds what the object held when it was written, which another version of the program may have written. That is a premise to record with the type, as the premise on a def is recorded, not a condition a rule can check.

## Replay

Ruby 3.4.10 and Lean 4.36.0, from the repository's root.

```sh
bin/lean-run --check verification/lean/BornObjects.lean
ruby verification/lean/born_objects_test.rb                   # about 20 s
```

## Decision and next test

The reading of `initialize` on main should ask the ancestors before it gives a type with no nil, in place of a list of the methods that build behind `new`.
After that, a subclass of `Time`, `Hash`, or `Date` whose `initialize` writes a variable gets the variable with nil, and a class under `Object` or an error class keeps its type.

Next is the count: on the four applications, how many variables typed with no nil belong to a class with an ancestor outside the texts other than the five read here, by ancestor. That says which reviewed claims are worth writing first.

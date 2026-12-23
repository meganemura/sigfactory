# Interface parameters

The paper and the first trial behind `SIGFACTORY_INTERFACES=1`, which gives a parameter with no type an RBS interface of the methods its body needs.
The rule as built, with an example, is in [the signatures](../../docs/signatures/README.md#parameters-with-an-interface-of-what-the-body-asks).
`lib/sigfactory/needs.rb` reads the bodies, and `lib/sigfactory/interfaces.rb` asks the callers.

## What the type claims

[The goals](../../docs/goals.md#where-types-come-from) say that how a body uses a value never gives a type: `x.downcase` does not make `x` a String.
The interface does not say what a value is. It says that every run of the method which ends without an exception calls these methods on it, so a value that lacks one of them never comes back from the call.
Every member returns `untyped`, so no value gains a type from an interface.
Coverage therefore counts these parameters apart from the ones with a class.

## The rule

Let `x` be a required, optional, or keyword parameter of a method that the application defines.

1. **Sure calls.** S holds the methods that all the ways out of the body have called on `x`: the normal end, each `return`, and each `throw`. A way that ends with `raise` asks for nothing. The body is read once for a value, once for nil, and once for false.
2. **The value that was passed.** A write that may put another value in the name ends the reading. Other uses of `x`, such as storing it, take nothing from S. A block that runs one time before its call returns (`tap`, `then`, `synchronize`, `transaction`) is read as the statements around it, and a `Rollback` raised in a transaction leaves its block and not the method.
3. **Handed on.** Where `x` is an argument of a call that surely reaches methods of the application, what they all need is needed too. `Klass.new(x)` reaches `initialize` only where the class has Ruby's own `new`.
4. **S says something.** Methods that every object answers are left out, and with none left there is no interface. Where the body calls them beside S, the type is the interface and `Object`.
5. **All bodies that may answer.** A method above or below counts with its own needs, and a method that something may define again gets none.
6. **A class wins,** and the interfaces are written after the last round of body inference.
7. **The callers have the last word.** The code is checked without the interfaces and with them. A new line stays only where the value surely lacks a method, the body asks for it before anything else can end the run, and nothing around the call may take the exception. Any other new line takes the interface away. A line in the body of the method itself is such a line, so a body that calls more than S on some way gets no interface. The code is checked twice: as sigfactory reads it, and as plain Steep reads the signatures by themselves.

The first version of the rule asked for more: that each read of `x` be a call of S, and that no caller pass a nil or an empty literal. The seventh condition took their place, since it asks the checker about the callers that exist.
A later one wrote each parameter over itself, untyped, at the head of its body, so a body could ask for more than its interface held. Only sigfactory's own check read the bodies so: plain Steep then refused 117 calls that were right in the bodies of three of the applications below, and the step went.

## What a trial gave

Before anything was built, the signatures were written by hand from the first version, laid over what `sigfactory rbs` wrote at 8143d7dd with types from bodies on:

| application | parameters | with an interface | one loaded class has all of S |
| --- | ---: | ---: | ---: |
| Writebook | 265 | 30 | 4 |
| Campfire | 484 | 77 | 13 |
| Lobsters | 484 | 48 | 7 |
| CodeTriage | 196 | 22 | 6 |

`sigfactory check` printed four more lines in all. One was false: `app/models/comment.rb:242` of Lobsters passes a `score` that `self.score ||= 1` set two lines above, and the checker still gives it a nil. The seventh condition is there for such a line.
tydy, asked to rename `Book#press`, stopped at both calls through the interface, since a `Book` may stand behind it. An interface alone therefore frees no name.

## One loaded class

The last column counts the parameters for which one class that the booted application holds, with its subclasses, has every method of S.
In the test suites of Writebook and Campfire, 9 of those 17 parameters were reached, and each value was of that class.
This is still a class from how a body uses a value, which the goals rule out. It is a name to suggest to a person, never a type to write.

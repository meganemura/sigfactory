# Constants written with a literal

`MAX_EDIT_MINS = 90` says its type, and sigfactory wrote it untyped, since the value comes from running the app's code.
With `SIGFACTORY_LITERAL_CONSTANTS=1` the constant is `::Integer`.
The switch is off by default, because one premise is left that neither the texts nor the booted app show.

## Which value a read finds

A read of `PI` in `Math::Probe` gives `Math::PI`, a Float, until `Math::Probe` assigns its own `PI = 90`.
A constant in a module around the reader, in a parent class, or from `const_missing` answers in the same way, before the assignment or after a removal.
The first rule asked which owner answers and lost to each of these.

The rule now asks about the last part of the name alone.
Every write of the name in any Ruby file of the app, tests and scripts included, must give one type.
Then it does not matter which owner a read finds, or when.
Three things can still answer, and each takes types away:

- A library that holds the name. Reflect asks every module of the booted process, private constants and autoloads that have not run included. On four apps this costs 19 of 191 names.
- A class that answers `const_missing` itself.
- Code that writes a constant it does not name: a computed `const_set` or send with something to hand on, an eval of a string, a template that may do so, a `load` of a file that is not Ruby by its name. A computed name counts as settled only where every caller of the method around it spells the name.

A list or a hash holds the types of its elements only where `freeze` is called on the literal itself.
Another `freeze`, `+`, `-`, or `*` in the app's texts, on any class or in a refinement, takes the types that stand on it away.
So does a `using`, since a refinement of a library does not show on the class.

## What is taken for granted

A library may hold, write, or remove the name only for a while during the boot, or be loaded after it.
The facts are one look at the app after the boot, so they cannot show it.
`sigfactory assumed` prints this.

## Measured

Calls whose result has a type, on 2d35ce96, off and on for the switch. The two columns are with types from bodies off and on.

| App | Types from bodies off | Types from bodies on | Constants typed |
| --- | ---: | ---: | ---: |
| CodeTriage | 1,311 to 1,320 | 1,394 to 1,403 | 7 |
| Writebook | 2,253 to 2,263 | 2,324 to 2,334 | 48 |
| Campfire | 3,240 to 3,273 | 3,280 to 3,313 | 68 |
| Lobsters | 7,063 to 7,117 | 7,184 to 7,238 | 70 |

The sum is 106 more calls in both.
Campfire gains two false errors: the checker leaves the type variable of `Hash#reduce` open where the start value is untyped, and then refuses `gsub` on it.

Nine reads on a booted shop, of which seven find another value than the constant's own, are in `test/probes/literal-constants/`.
All seven stay untyped with Steep and scarp, and the two controls have a type that holds the value.

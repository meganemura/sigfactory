# Which forms of RBS do we leave out, and what would bring each one in?

sigfactory wrote a class or `untyped` for most values of an application's own code. A parameter typed by an interface showed that a class is not the only true thing a signature can say. We read the syntax of rbs 4.2.0 for the other forms, ran the candidates in Steep 2.1.0 and scarp 0.3.3, and counted where application code has their shape.

Five forms look worth building first: a tuple for a new list of fixed length, `void` for a result nobody reads, the types a method hands to its block, `self`, and a class with a type parameter that defaults to `untyped`. This page is about the others.

The first version of this page left several of them out because few methods have their shape. That was the wrong test, and we changed it the same day. An application says how much a form gives there, and nothing about whether the form is right. A true type that is narrower than `untyped` is worth writing for one method. So the table now has two kinds of rows: forms we take, each with the rule it waits for, and forms left out because they are untrue, refuse code that runs, or are no narrower.

## How we decided

A form is taken when all three hold:

1. **It is exact.** The type holds every value the code gives, by a rule that reads the code. A name or a guess about use is no evidence ([the goals](../../goals.md)).
2. **It refuses no code that runs.** Both checkers accept the right calls.
3. **It tells the reader something.** A type that every value fits closes a slot and says nothing.

A count is no reason to leave a form out. It only helps to choose what comes first. The counts here are ceilings. A script read the shape of the text in `app/` and `lib/` of CodeTriage, Writebook and Lobsters: 1,638 methods, 789 of them with an untyped result, and 811 parameters. No type was written for them, so a rule would reach fewer. Campfire was not counted.

| Form | Decision | Count | What it waits for |
|---|---|---|---|
| `bot` | taken | 3 methods | the rule that nothing replaces `raise` |
| Record `{ id: Integer }` | taken | 4 methods | the rule for tuples, read for a hash |
| `[T] (T) -> T` | taken | 1 method | a body read with the parameter untyped |
| Union of literals, as a result | taken | not counted | a rule on what callers put beside the value |
| A class or an interface | taken | 7 parameters | interfaces on `main` |
| Overloads | in trial | 8 methods | an answer for calls with an untyped argument |
| Union of literals, as a parameter | left out | 0 methods | a caller whose value the checker knows as a literal |
| Recursive JSON type | left out | 9 calls of `JSON.parse` | narrowing, or a declared shape |
| `top`, `boolish` | left out | 15 parameters never read | a count of its own beside the typed ones |

## Record

**What it says.** `def options = { id: 1, name: "a" }` gives `{ id: Integer, name: String }`. Steep and scarp both type `options[:id]` as `Integer` and both match a record spread into keywords. Today such a hash stays untyped, since the checker widens it to `Hash[Symbol, X]`, which refuses the keyword calls the code makes with it.

**What it waits for.** A record is only true of a hash that nobody changes: after `delete(:id)` or `merge!`, the keys are no longer the ones the type names. A tuple has the same problem, and the rule for it answers it: the literal is new at each call, and the type stands only while every use of the value is a read. The same rule can then read a hash. In a trial, reads such as `each`, `fetch`, `merge`, `keys`, and `map` on a record drew no refusal from either checker.

## `[T] (T) -> T`

**What it says.** A method returns the very thing it was given, whatever that is. The caller keeps the type it passed in.

**What it waits for.** Every exit has to give the parameter itself, with no write to it on the way. The body cannot be checked under the type: `x` is a `T`, and a `T` has no methods, so `x.name; x` is refused although it runs. The body has to be read with the parameter untyped, as it is for interfaces. An interface as the bound, `[T < _Named] (T) -> T`, says more, and comes with the interfaces.

## Overloads

**What it says.** `(nil) -> nil | (User) -> String` ties the result to the argument, and a method that calls more on its argument when a flag is true can say so for each value of the flag.

**Why it is only in trial.** The type is narrower and can be exact. The trouble is at the call: where an argument is untyped, the checker takes the first overload that fits. With `(nil) -> nil | (String) -> Integer` an untyped argument gives nil, and with the two in the other order it gives `Integer`. Either one can be false. sigfactory already holds back library results for this reason.

**What would bring it in.** A rule that writes the overloads only where every call the checker sees decides between them, or a checker that answers `untyped`, or the union of what the overloads return, when an untyped argument decides.

## Union of literals

**As a result, taken.** A method whose every exit is a symbol, an integer, true, or false returns exactly that union, `:asc | :desc`. A caller's `when :ascending` is then named as a branch that never runs, and it is one. A string is left out, frozen or not: `dup` of a value typed `"asc"` is typed `"asc"` too, and a copy can change.

**What it waits for.** A list made from the value takes its narrow type. After `list = [direction]`, both checkers refuse `list << :other`, and after `h = { direction => 1 }` they refuse `h[:other] = 2`. Both run. So the union stands only while no caller puts the value in a collection that something else goes into, which is a rule on uses like the one for tuples.

**As a parameter, left out.** `(:asc | :desc) -> Relation` is exact only where the method refuses every other value, by an `else` that raises, by `fetch` on a constant hash, or by `raise unless ALLOWED.include?(x)`. The literals a body compares with are not the ones it accepts: with no `else`, another symbol runs and gives nil. Even where the method raises, a caller that holds a plain `Symbol` is refused though its value may be right. We would take the form where every call passes a value the checker knows as a literal.

## Recursive JSON type

**What it would say.** RBS can name everything `JSON.parse` gives: `type json = nil | bool | Integer | Float | String | Array[json] | Hash[String, json]`.

**Why not now.** It is true, and it makes the usual code wrong. `JSON.parse(body)["user"]["name"]` runs, and the checker refuses `[]` on nil, on a boolean, and on each other arm. Nearly every reader of one would become a finding that the author cannot act on.

**What would change that.** Code that tests each value before it reads it: inside `if value.is_a?(Hash)`, both checkers accept `value["user"]`. If most readers in an application are written so, the alias costs little there. Otherwise, a shape the author declares where the value comes in: one line there types every read after it, and `sigfactory untyped --lines` is the place to suggest it. The type for that is a record, not this alias.

## `bot`

**What it says.** The method never returns, as one that always raises.

**What it gives.** After `fail!(message) if name.nil?`, both checkers still take `name` for nil unless `fail!` is `bot`, and refuse `name.upcase` on the next line. With `bot` they follow the code. In a trial with such calls in a condition, a block, a branch, and before a `rescue`, `bot` brought no refusal of code that runs.

**What it waits for.** The rule is short: every path through the body ends in Ruby's own `raise`, and nothing answers `raise`, or the method, in its place.

## `top` and `boolish`

**What it would say.** The method takes anything, and asks nothing of it.

**Why not now.** For a parameter that the body never reads, `top` is exact, and it is no narrower than `untyped`: both take every value. A caller learns nothing it can act on, and a slot counted as typed would raise the coverage with no fact behind it.

**What would change that.** A measure with a column for it. "The body asks nothing of this" is worth knowing for someone who reads the untyped list, because no type is missing there. We would write it once the coverage counts such slots apart from classes and interfaces, so that the number cannot be mistaken for a type.

**Later the same day.** That count is there. With `SIGFACTORY_INTERFACES=1`, a parameter whose body asks nothing of it is marked `any` in `.sigfactory/results.json`, apart from the ones with a class and the ones with an interface: 37 of 259 parameters on Writebook, 18 of 181 on CodeTriage, and 48 of 426 on Lobsters. The signature still says `untyped`. With `top`, a checker refuses `name.to_s` in the method's own body, though every object answers it, so the word waits for a way to read the body apart from what the callers see.

## Forms that take part of a value

Two more forms came up in the experiments. They are accepted with a limit, and the limit is the part to come back to. A third, a class or an interface as one type, has no such limit.

- **The result of a block in the method's result**, `[R] () { (User) -> R } -> R`. A caller's block that ends with `break 3` or `next nil` is refused, though both run. The types handed to the block have no such problem, so those come first. We would add `R` when the rule can see that no caller leaves its block early, or when the checkers read `break` and `next` into `R`.
- **A class or an interface**, `String | _Named`. It is the right type for a body that asks `x.is_a?(String)` first. An interface has no `is_a?`, so the checker refuses the test itself, and the body has to be read with the parameter untyped, as it is for interfaces today. It is narrower and exact, so it comes with the interfaces.
- **An interface whose methods return interfaces**, for `x.user.name`. It is narrower than the flat one and finds a mistake one step deeper. The step between can be nil, which the body may know and the interface cannot say, so it waits for a rule that writes the nil. The flat interfaces come first.

## Come back to this page

Read it again when the interfaces or the tuples are on by default, when a gem without Rails becomes a target, and when Steep changes how it chooses an overload by an untyped argument. The sections above give the shape to look for.

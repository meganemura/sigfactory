# Which forms of RBS do we leave out, and what would bring each one in?

sigfactory wrote a class or `untyped` for most values of an application's own code. A parameter typed by an interface showed that a class is not the only true thing a signature can say. We read the syntax of rbs 4.2.0 for the other forms, ran the candidates in Steep 2.1.0 and scarp 0.3.3, and counted where application code has their shape.

Five forms look worth building: a tuple for a new list of fixed length, `void` for a result nobody reads, the types a method hands to its block, `self`, and a class with a type parameter that defaults to `untyped`. This page is about the others. "Left out" is a decision for now. Each section says why, and what we would have to learn to take the form.

## How we decided

A form is taken when all three hold:

1. **It is exact.** The type holds every value the code gives, by a rule that reads the code. A name or a guess about use is no evidence ([the goals](../../goals.md)).
2. **It refuses no code that runs.** Both checkers accept the right calls.
3. **It tells the reader something.** A type that every value fits closes a slot and says nothing.

The counts are ceilings. A script read the shape of the text in `app/` and `lib/` of CodeTriage, Writebook and Lobsters: 1,638 methods, 789 of them with an untyped result, and 811 parameters. No type was written for them, so a rule would reach fewer. Campfire was not counted.

| Form | What stops it | Count | What would bring it in |
|---|---|---|---|
| Record `{ id: Integer }` | few values, and its keys can change | 4 methods | callers that read a written key, and the rule for tuples holding on `main` |
| `[T] (T) -> T` | almost no method | 1 method | generic helpers in gems, or a bound from an interface |
| Overloads | few methods, and an untyped argument picks one | 8 methods | a checker that does not choose by an untyped argument |
| Union of literals `:asc \| :desc` | the code does not refuse other values | 0 methods | a proof that every caller is seen, or code that raises |
| Recursive JSON type | every `json["a"]` is refused | 9 calls of `JSON.parse` | narrowing, or a declared shape |
| `bot` | few methods | 3 methods | a refusal or a dead branch that it settles |
| `top`, `boolish` | says nothing to a caller | 15 parameters never read | a count of its own beside the typed ones |

## Record

**What it would say.** `def options = { id: 1, name: "a" }` gives `{ id: Integer, name: String }`. Steep and scarp both type `options[:id]` as `Integer` and both match a record spread into keywords.

**Why not now.** Four untyped results in the three applications are a hash with its keys written out. An earlier study found no call in the applications that would gain a type from one. A record is also only true of a hash that nobody changes: after `delete(:id)` or `merge!`, the keys are no longer the ones the type names. Today such a hash stays untyped, since the checker widens it to `Hash[Symbol, X]`, which refuses the keyword calls the code makes with it.

**What would change that.** This is the form closest to being taken. A tuple has the same problem, and the rule for it answers it: the literal is new at each call, and the type stands only while every use of the value is a read. Once that rule stands on `main`, the same rule can read a hash. We would take it when a measurement finds callers that read a written key, or spread the hash into keywords, and gain a type or lose a false finding.

## `[T] (T) -> T`

**What it would say.** A method returns the very thing it was given, whatever that is.

**Why not now.** One method in the three applications returns a parameter on every exit. The body also cannot be checked under the type: `x` is a `T`, and a `T` has no methods, so `x.name; x` is refused although it runs. The body has to be read with the parameter untyped.

**What would change that.** Two things. The first is a library with such helpers whose callers are not in view, since there no class can be found from the calls. In five small gems with written signatures, 31 of 1,972 methods are generic. The second is an interface as the bound, `[T < _Named] (T) -> T`: a parameter typed by what the body needs, and handed back, would otherwise lose its class on the way out. That case comes with the interfaces, so we count it again when they are on.

## Overloads

**What it would say.** `(nil) -> nil | (User) -> String` ties the result to the argument.

**Why not now.** Eight methods in the three applications have the plainest such shape, nil in and nil out. The rule would have to show that each branch belongs to one type of argument. The larger cost is at the call: where an argument is untyped, the checker takes the first overload that fits: with `(nil) -> nil | (String) -> Integer` an untyped argument gives nil, and with the two in the other order it gives `Integer`. sigfactory already holds back library results for this reason, and overloads of our own would add places where it happens.

**What would change that.** A checker that answers `untyped`, or the union of what the overloads return, when an untyped argument decides between them. Short of that, enough typed arguments: when most calls of such methods have an argument with a type, the choice is sure, and the shape can be counted again.

## Union of literals

**What it would say.** `(:asc | :desc) -> Relation` refuses `:ascending` where it is written.

**Why not now.** The type is exact only where the method refuses every other value. We looked for a `case` on a parameter whose `else` raises, and found none in the three applications. The literals a body compares with are not the ones it accepts: with no `else`, another symbol runs and gives nil. Reading the values the callers pass today says what they pass, and not what the method takes.

**What would change that.** Code that settles the set by itself: an `else` that raises, `fetch` on a constant hash with literal keys, or `raise unless ALLOWED.include?(x)` with a constant nobody changes. For a result, it is a method whose every exit is a literal: that union is exact today. The checker widens it to `Symbol`, and we would write the literals when a caller's `case` gains from it.

## Recursive JSON type

**What it would say.** RBS can name everything `JSON.parse` gives: `type json = nil | bool | Integer | Float | String | Array[json] | Hash[String, json]`.

**Why not now.** It is true, and it makes the usual code wrong. `JSON.parse(body)["user"]["name"]` runs, and the checker refuses `[]` on nil, on a boolean, and on each other arm. The applications have nine calls of `JSON.parse`, so nearly every reader of one would become a finding that the author cannot act on.

**What would change that.** Code that tests each value before it reads it: inside `if value.is_a?(Hash)`, both checkers accept `value["user"]`. If most readers in an application are written so, the alias costs little there. Otherwise, a shape the author declares where the value comes in: one line there types every read after it, and `sigfactory untyped --lines` is the place to suggest it. The type for that is a record, not this alias.

## `bot`

**What it would say.** The method never returns, as one that always raises.

**Why not now.** Three methods in the three applications have that shape. A caller has no value to read, so no call gains a type.

**What would change that.** A finding it settles. After `fail!(message) if name.nil?`, both checkers still take `name` for nil unless `fail!` is `bot`, and refuse `name.upcase` on the next line. One such false finding in an application is enough to take the form, since the rule is simple: every path through the body ends in Ruby's own `raise`, and nothing answers `raise` in its place.

## `top` and `boolish`

**What it would say.** The method takes anything, and asks nothing of it.

**Why not now.** For a parameter that the body never reads, `top` is exact, and 15 of the 811 parameters are like that. A caller learns nothing it can act on, and a slot counted as typed would raise the coverage with no fact behind it.

**What would change that.** A measure with a column for it. "The body asks nothing of this" is worth knowing for someone who reads the untyped list, because no type is missing there. We would write it once the coverage counts such slots apart from classes and interfaces, so that the number cannot be mistaken for a type.

## Forms that take part of a value

Three more forms came up in the experiments. They are accepted with a limit, and the limit is the part to come back to.

- **The result of a block in the method's result**, `[R] () { (User) -> R } -> R`. A caller's block that ends with `break 3` or `next nil` is refused, though both run. The types handed to the block have no such problem, so those come first. We would add `R` when the rule can see that no caller leaves its block early, or when the checkers read `break` and `next` into `R`.
- **A class or an interface**, `String | _Named`. It is the right type for a body that asks `x.is_a?(String)` first. An interface has no `is_a?`, so the checker refuses the test itself, and the body has to be read with the parameter untyped, as it is for interfaces today. Seven parameters have the shape.
- **An interface whose methods return interfaces**, for `x.user.name`. It finds a mistake one step deeper, and it closes no slot that the flat one leaves open. The step between can be nil, which the body may know and the interface cannot say. We would take it when the flat interfaces have shown that their findings are right.

## Come back to this page

Count again when the interfaces or the tuples are on by default, when a gem without Rails becomes a target, and when Steep changes how it chooses an overload by an untyped argument. The sections above give the shape to look for.

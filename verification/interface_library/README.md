# Parameters that go to a library's method

A rule on paper, in addition to the one that gives a parameter an RBS interface of the methods its body surely calls on it.
That rule leaves out a parameter that the body hands on to a library. Nothing in `lib/` writes these yet.

```ruby
def self.generate!(user:, scope:)
  create!(user: user, scope: scope, digest: digest(token))
end
```

`create!` is Active Record's, and the signature that sigfactory writes for it says what it takes at each place: `?user: ::User?`, `?scope: ::String`.
So a caller that passes an Account as `user` is wrong for the reason the checker gives at `create!(user: account)`. Today it says nothing, since `user` is untyped.

```rbs
def self.generate!: (user: ::User?, scope: ::String) -> untyped
```

## What the type claims

It does not say what the value is, and nothing about how the body uses it. It says **what the library's method takes at the place the value goes to**.
The source of the type is the signature of that method, which stands already: Ruby's own, a shipped contract that holds in the application, or the queries that sigfactory writes for a model.
So a finding at a caller is one that the checker gives at the inner call as soon as it knows the argument. The rule moves it to the caller, and adds no premise. If the library's signature is wrong, the finding is wrong at a direct call too.

The type is a demand, so no value may gain a type from it. Condition 4 keeps every other use of the parameter out, and condition 7 keeps it out of the inference.
Coverage counts these parameters in a row of their own, "what a library takes", apart from the ones with a class and the ones with an interface.

## The rule

Let `x` be a required, optional, or keyword parameter of a method that the application defines, for which the callers settle no type.

1. **A sure hand-over.** On every run of the body that ends without an exception, `x` itself is an argument of a call: not under a condition, in a loop, a block, a `rescue`, the right side of `&&`, `||`, `||=`, or `&&=`, or the arguments of an outer `&.` call, and no `return`, `next`, `break`, or `throw` can come before it. An element of an array, a value of a hash, a splat, and a string that holds `x` are not `x` itself.
2. **One method of a library.** The checker resolved the call to one declaration, and it is a library's: no Ruby of the application defines, overrides, or replaces the method where the call may reach it. The questions are the ones a shipped contract answers before it gives a type.
3. **A type that is known.** The signature gives the place a type `T` with no `untyped`, `top`, `void`, `self`, `instance`, `class`, or type variable of the method in it, and some object is no `T`: `_ToS` holds everything. Where the method has several overloads, every one that the call's shape can reach gives the place the same `T`.
4. **Every read is known.** Each other read of `x` is one more hand-over to a place with the same `T`, on any run, or is put into a string. A read that calls a method on `x`, stores it, returns it, tests it, or hands it to anything else fails.
5. **No write.** Nothing in the body writes `x`, and nothing writes a local by its name.
6. **Callers.** The condition is the one for interfaces, with "is a `T`" in place of "has the methods". Each argument's type is taken as the inference takes it. Every arm is a `T`: fine. No arm can be one: a finding. Anything else takes the type away: a union with one arm that is a `T`, a parent class of one, a module, an argument held as untyped. A call before the hand-over that may raise takes it away at a surely wrong caller too.
7. **After the rounds.** The types are written once the rounds of body inference have settled, and no rule reads a call as resolved because of one.
8. **The body still checks.** With the type written, the checker reports in the body what it reported without it. Otherwise the parameter stays untyped. An overloaded method may refuse a union that each of its overloads takes in part.
9. **One body.** No class of the application overrides the method, and no other definition may answer in its place.

A default value is an argument like any other: one that is no `T` takes the type away.

## What is left out, and why

- **A place that takes anything.** `render`, `link_to`, `tag`, and `cache` are untyped at most places, and rightly so. `top` would be exact and says nothing, so it is not written and not counted.
- **A value that the body calls a method on and hands on.** The interface rule and this one could meet in `T & _Needs_x`. An intersection makes each call in the body one on `T`, so a value would gain a type from a demand. Left for later.
- **A hand-over on some runs only.** `create!(user: user) if user` refuses nothing for sure.

## How many there are

Counted on four applications, with body inference and templates on. The parameters are the ones no caller settles.

| | Campfire | CodeTriage | Writebook | Lobsters | All |
| --- | ---: | ---: | ---: | ---: | ---: |
| Handed to a library's method on every run | 38 | 29 | 52 | 63 | 182 |
| The signature gives that place a known type | 13 | 19 | 24 | 41 | 97 |
| Every other read is known too (condition 4) | 12 | 13 | 22 | 36 | 83 |
| Of these, a type that some object is not (`_ToS` left out) | 12 | 12 | 22 | 32 | 78 |

The last row is a ceiling: conditions 2, 6, 8, and 9 are not counted yet.
Most of the 97 go to a model's own queries: `create!`, `create`, `update!`, and `new` (a column's or an association's type), and `where` and `find_by` (a column's type, or a list, a range, or a relation of it). The rest go to `File.join`, `IO.write`, `Digest`, `OpenSSL`, and `IPAddr.new`.
The 85 with no known type go to `render`, `link_to`, `sanitize`, the route helpers, `perform_later`, and `Kernel#Array`, and stay untyped.

## Open questions

- `T` in a query is wide: `where(user: x)` takes a User, an Array of them, or a relation. The type is exact, and it finds a caller that passes an id of another table. Is it worth its length in a signature? An alias per column would shorten it.
- Active Record casts what a column is given, so `create!(scope: :read)` runs. The checker refuses it at the direct call today. The rule repeats that verdict at the caller, one step away from the line that causes it.
- Which false finding can still come from a parameter that meets all nine conditions?

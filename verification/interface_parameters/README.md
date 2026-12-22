# Interface parameters

A rule on paper: the parameter of a method gets an RBS interface of the methods that the body calls on it, where no class can be settled.
Nothing in `lib/` writes one yet.

```ruby
def start_new_session_for(user)
  user.sessions.start!(user_agent: request.user_agent)
end
```

```rbs
interface _Needs_sessions
  def sessions: (?) -> untyped
end

def start_new_session_for: (_Needs_sessions user) -> untyped
```

## What the type claims

[The goals](../../docs/goals.md#where-types-come-from) say that how a body uses a value never gives a type: `x.downcase` does not make `x` a String.
The interface does not say what `user` is. It says that a run of the method asks the value for `sessions`, so a value that has no such method raises.
Every member returns `untyped`, so no value gains a type from an interface.
Coverage therefore counts these parameters, and the calls on them, apart from the ones with a class.

## The rule

Let `x` be a required, optional, or keyword parameter of a method that the application defines, and S the methods the body surely calls on it.
`x` gets the interface of S where all of these hold. Otherwise it stays `untyped`, with the first condition that fails as the reason.

1. **Sure calls.** A call `x.m(...)` is in S when every run of the body that ends without an exception reaches it: it is not under a condition, in a loop, a block, a `rescue`, or the right side of `&&` or `||`, and no `return`, `next`, `break`, or `throw` can come before it.
2. **Every read is known.** Each read of `x` is the receiver of a call of a method in S, or is put into a string. A read that hands `x` on, stores it, returns it, tests it, or calls it with `&.` fails. So does a `super` with no argument list, which hands `x` on unseen.
3. **No write.** Nothing in the body writes `x`, and nothing writes a local by its name (`binding`, a string run as code).
4. **S is not empty,** and holds no method that every object answers, such as `==`, `to_s`, or `nil?`.
5. **Public.** No class of the application defines a method of S as private or protected. An interface is met by public methods alone, and `other.secret` in a class may call a protected one.
6. **No nil and no empty literal.** The default is not nil, `{}`, or `[]`, and no caller that the checker read passes a type with nil in it, or an empty literal. The nil may be one that the checker does not see is gone.
7. **No caller that answers at run time.** No caller passes a type whose class defines `method_missing`.
8. **One body.** No class of the application overrides the method, and no other definition may answer in its place. A caller that holds the parent class may reach a body that asks for less.
9. **A class wins.** Where the callers settle a class, the class is written.
10. **After the rounds.** The interfaces are written once the rounds of body inference have settled. In a round, a call on an interface would count as one the checker resolved, and rules that ask whether an unresolved call may reach a method or a writer would stop seeing it.

## What a trial gave

Signatures written by hand from conditions 1, 2, 4, and the literals of 6, laid over what `sigfactory rbs` wrote at 8143d7dd with types from bodies on:

| application | parameters | with an interface | one loaded class has all of S |
| --- | ---: | ---: | ---: |
| Writebook | 265 | 30 | 4 |
| Campfire | 484 | 77 | 13 |
| Lobsters | 484 | 48 | 7 |
| CodeTriage | 196 | 22 | 6 |

`sigfactory check` printed four more lines in all, none of them in Writebook or Campfire.

- `app/models/comment.rb:242` of Lobsters is false: `self.score ||= 1` stands two lines above, and the checker still gives `score` a nil. Condition 6 is there for it. With that parameter left out by hand, the line was gone.
- Two lines say that a signature declares a protected method public, and one is a helper that lost its note on self because an application file declared it. Both come from writing the trial as the application's own signatures.

A planted fault, `start_new_session_for user.id`, was reported with the interface and not without it.
tydy, asked to rename `Book#press`, stopped at both calls through the interface, since a `Book` may stand behind it. An interface alone therefore frees no name.

## One loaded class

The last column counts the parameters for which one class that the booted application holds, with its subclasses, has every method of S.
In the test suites of Writebook and Campfire, 9 of those 17 parameters were reached, and each value was of that class.
This is still a class from how a body uses a value, which the goals rule out. It is a name to suggest to a person, never a type to write.

## Open questions

- A value stored first (`@x = x` in `initialize`) fails condition 2. The calls on `@x` sit in other methods, which may never run, so they need a rule of their own.
- Which false finding can still come from a parameter that meets all ten conditions?

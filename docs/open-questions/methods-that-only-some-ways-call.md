# May the interface of a parameter name a method that only some ways through the body call?

## What is unsure

```ruby
def notice(person)
  person.verified? if Time.now.monday?
end
```

A person with no `verified?` runs every day but Monday.
An interface with `verified?` would refuse a caller whose value lacks it, though most of its runs end well.
The goals say that what sigfactory writes holds, and that a call that runs is not refused.
They also say that `untyped` is as rare as possible, and a value with no `verified?` is a mistake that waits for a Monday.

## What the code does now

The parameter stays `untyped`, unless something else gives it a type:

- every caller of the method is seen, and the values they pass have a class
- the condition is another parameter that a caller writes as `true`, `false`, or `nil`: then the method gets one overload for each truth (`InterfaceFlags`)
- the methods are ones that every object answers, such as `to_s`: then only a `BasicObject` lacks one, and the interface names them (`AnyValue`)

A condition that compares another parameter with a constant or a literal, as `if verb == :get` does, gives no overloads.
RBS could name `:get` in one, but a caller that passes a constant holding a string has the type `String`, which chooses none of them.
Six parameters of the four target applications have such a condition, five of them in one method.

`Needs` keeps the methods of every way apart from the methods of some way, and `Interfaces` writes only the first.

## Size

111 parameters in `app/` and `lib/` of the four target applications (December 24, 2026): Campfire 43, Lobsters 35, Writebook 17, and CodeTriage 16.
That is a fifth of the 569 parameters there that have no type, and the largest group with one cause.
Most of their callers pass a value that has no type itself, and the checker refuses no such value.
So the count below would be near 0 for these applications, and it would say little about others.

## What would settle it

- A decision that an interface may ask for what some run needs. Such a refusal would then need words of its own, since the call it names may run.
- Or a count, on the target applications, of the callers whose value lacks such a method. Where it is 0, the refusal costs nothing today, and what is left is whether the type may say it.

# What a caller may hand to a parameter with an interface

A rule on paper gives a parameter an RBS interface of the methods that the body surely calls on it. Its conditions say when the interface is right about the body. The findings come up at the callers, so `cases.rb` holds 104 small classes that pass a value, or call one directly for comparison. Each runs in Ruby in a booted copy of the shop, and then through `sigfactory check` without and with the interfaces that the trial of the rule writes.

In 36 of them the check prints a new finding and Ruby raises nothing. Steep and scarp print the same ones. The 9 planted mistakes are all reported. The shapes of a value make no trouble: a record, a tuple, a lambda, a class, a range, a relation, a library's object, a method that takes a block, and an operator all fit `(?) -> untyped`.

17 of the 36 stop at a condition the rule already has (nil, one body, no write, `method_missing`), once it is read as widely as below. The other 19 meet all of them.

## One condition on callers, in place of two

An argument's type says that the value is of that class or of one below it. It does not say that the value lacks a method. So a finding is right only where no value of the type can have the methods.

After the rounds, take each call that the checker read to the method, with the type of the argument as the rounds take it (`unfollowed_lines` in `Workspace#settle`, and `Project#calls`), not as the checker prints it:

- **Every arm of the type has the methods:** the call is fine.
- **No arm can have them:** the call is a finding.
- **Anything else takes the interface away.** This is a union of which one arm has them, nil among the arms, an untyped argument that the checker gave a type, `Object`, or `self`.

An arm can have a method where the booted app shows one of these:

- the class, or a class below it, defines the method. For `self` in a module, that is every class that includes it, and for a class object, the class objects below it;
- the class answers through `method_missing`, which is often private, so ask for both. `OpenStruct`, `SimpleDelegator`, and `ActiveSupport::OrderedOptions` are such classes;
- a text of the app, tests included, gives a method of that name to something other than a plain class: a `def` on an object, `define_singleton_method`, `refine`, or a module.

This takes the place of the conditions on nil and on `method_missing`. `callers.rb` tries it on the findings. It takes away 17 of the 19, and in an app of their own every one of the 8 mistakes of `cases.rb` stays. The third item asks by the name alone, so one test object with `def fake.total` takes the interfaces that need `total` away wherever a caller does not fit.

## The body

1. **What stands before the first call.** `allow!(allowed); order.total` may raise or throw in `allow!`, and the caller that passes nil rescues it. The text of the body does not show that. Where a call that is not on the parameter comes first, a caller that surely passes a wrong value takes the interface away too. Nothing else changes, so a right caller costs nothing. In the source of one target, 15 of 83 parameters have such a call.
2. **`defined?(item.title)`** calls nothing.
3. **The default of another parameter** is part of the body: `def line(order, text = label(order))` hands `order` on.
4. **A write counts wherever it stands,** in a branch and in a block too.
5. **A class method and an instance method of one name are two methods.** The trial's writer keeps one entry for both.

## After the rounds

A call on an interface comes out of `Project#calls` as typed, and as one that reached `_Needs_line#line`. Two readers outside the rounds take that as proof:

- `Parameters.seen`, which `CLI#guard_starts` asks after the rounds. A public method counts as called on self alone once its one outside caller holds an interface. `Guarded` then starts it as guarded, and a nil that is there may be called gone. Shown on `OutsideCaller`: not seen without the interface, seen with it.
- `LineAdvice` counts the calls whose receiver is `untyped`. A parameter with an interface leaves the list of the lines a person can add, though the class is still what is missing there.

One place settles both, and the next reader too: `Project#calls` and `Project#queries` answer a call on one of these interfaces as a call with an untyped receiver that reached nothing.

## Run

```bash
export SIGFACTORY=<checkout> SHOP=<booted copy of test/fixture/shop> WRITER=<script that writes sig/interface_parameters.rbs>
ruby verification/interface_callers/run.rb APP [NAMES]
bundle exec ruby verification/interface_callers/callers.rb APP
```

The counts are from five apps, one for each group of cases. With all of them in one app, `GuardMethod` and `MistakeColumn` print nothing, since the other cases take a type away there.

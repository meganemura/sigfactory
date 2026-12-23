# A method that always raises, written `-> bot`

The rule on paper writes `-> bot` for a def whose every path ends in a bare `raise` or `fail`, or in a call on self of such a def. Two things are asked of it: can the call give a value all the same (`returns.rb`), and what do the checkers say of callers that run (`callers.rb`)?

```bash
ruby verification/bot_results/returns.rb
bundle exec ruby verification/bot_results/callers.rb /tmp/desk      # Steep and scarp, 10 s
bundle exec ruby verification/bot_results/or_raise.rb /tmp/or_raise # Steep and scarp, 3 s
```

## The call gives a value

`returns.rb` reads the text of 26 defs with the points of the paper that a text decides, and runs each. 24 pass them. In 19 the call gives its caller a value.

1. **A block that breaks (5).** `def stop!(text = nil) = raise(text || yield)`, and `stop! { break 5 }` gives 5. The same for `raise(work.call)` with `&work`, for an error that is handed the block, and through another bot method. None of the paper's points holds it. Condition: the def, and each bot def it calls, runs no block it is given: no `yield`, no block parameter, no `super`, no `Proc.new`.
2. **A `raise` that is not Kernel's (8).** A class under BasicObject with `method_missing`, a delegator whose target answers `raise`, `Thread` and `Fiber` (their own `raise` returns when the thread is over, or when the fiber rescues), a Struct or Data member or an `attr_reader` called `fail`, and a module whose host has a `raise`. Point 4 asks for this. The set of a def in a module is every class that includes it. `Raises`, the rule for raising ends, already asks the same question with these answers, so this rule can take it as it is.
3. **Another def answers the call (6).** A subclass, a subclass that undefines it and has `method_missing`, one object, a refinement, a module in front, a text that is run. Point 5 and the holds of every other result close them.

The rest leave the call without a value: a safe call on nil, `throw` in `exception`, `return` in a proc. Point 3 may let `throw` and `exit` stand.

## What the checkers say

`callers.rb` has 69 callers that run to their end, with a guard, a rescue, `fetch { stop! }`, `Hash.new { stop! }`, a loop, a memo, and so on. Each is checked with `-> untyped` and with `-> bot`, then once more with a planted mistake on its last line. Steep 2.1.0 and scarp 0.3.3 say the same.

- 4 false findings go: `stop! if name.nil?`, `unless`, `or`, and a class's own method.
- **No planted mistake is lost.** The code after the call is checked in every caller, also after a rescue or a block that rescues.
- 5 callers are refused that `untyped` accepts: `name ||= stop!` and then `name.upcase`, `(name = stop!) rescue 1`, `row = stop! { break "cd" }`, `stop!.upcase`, `!stop!`. All but the second say "Type `bot` does not have method".

`name ||= raise("no name")` has the same line today, with the setting that every app has. `or_raise.rb` has 11 forms, and both checkers refuse 8: a local, a parameter, a keyword, the value of the write ("Type `bot` does not have method"), and an instance variable, which keeps its nil. The checkers give a local after `||=` the type of the right side alone, so `name.upcase` is refused, whatever `name` was. `name = name || raise("no name")` is quiet.

Conditions: a refusal of a call on a value of type `bot` is dropped, since no such call runs. And a local after `name ||= value` has the type it had, without nil and false, or that of the value.

## The built rule

534eda6ea writes `bot` (`SIGFACTORY_BOT_RESULTS=1`). The cases here are in the form of `bin/probe`:

```bash
bundle exec bin/probe --env SIGFACTORY_BOT_RESULTS=1 verification/bot_results/kernel_cases.rb verification/bot_results/order_cases.rb
```

- **What the text decides holds.** `order_cases.rb` has 27 texts where another def answers, the def goes on, or a method it ends in is not the one it seems: none is wrong.
- **Whose `raise` it is does not.** `kernel_cases.rb` has 28 texts where `raise` or `fail` is not Kernel's: 7 are written `bot` and give a value. `Writer#kernels?` names four classes with a `raise` of their own and takes the methods of a superclass from the signatures, so it misses a class whose methods the signatures do not hold.
  1. An object under a library's class that answers by a name it is given: `OpenStruct.new(fail: 5)` (its own class and one below it), `WeakRef`, `DelegateClass(Alarm)`.
  2. A superclass that is computed: `Struct.new(*FIELDS)` and `Data.define(*FIELDS)`.
  3. A module that the app mixes into a class of Ruby's own: `Thread.include(Stops)`.

The rule for raising ends (e1d2b236f) asks the same question, and `Raises.free` with `Writer#raising_owners` keep all 28 texts and the ones of `verification/raising_ends/` untyped. Condition: `bot` takes that answer in place of `raise_ends?` and `kernels?`.

That answer also gives more. `raise_ends?` holds every def of an app where one class has a `prepend` or a file is loaded by a computed name, since either may define any method. The fixture shop has both, so no method of it is `bot`, not even a plain class whose method is `raise("x")`.

# What a caller may hand to a parameter with an interface

A rule on paper gives a parameter an RBS interface of the methods that the body surely calls on it. Its conditions say when the interface is right about the body. The findings come up at the callers, so `cases.rb` holds 145 small classes that pass a value, or call one directly for comparison. Each runs in Ruby in a booted copy of the shop, and then through `sigfactory check` without and with the interfaces that the trial of the rule writes.

The first 104 were written for the rule on paper. In 36 of them the check prints a new finding and Ruby raises nothing. Steep and scarp print the same ones. The 9 planted mistakes are all reported. The shapes of a value make no trouble: a record, a tuple, a lambda, a class, a range, a relation, a library's object, a method that takes a block, and an operator all fit `(?) -> untyped`.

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

## The writer inside sigfactory

`SIGFACTORY_INTERFACES=1` writes the interfaces and keeps a new line only where no value of the argument's type can have a method that the body calls first. Of the 104 cases one still gives a false finding (`Presenter`, a `SimpleDelegator`), and 5 of the 9 planted mistakes are reported. The other mistakes pass a text, a list, or a class, which the writer does not judge. The 41 newer cases ask where that judgement is wrong.

**The value answers after all** (family `answers`). The writer has its own list of the ways an object gets a method that its class does not show. It reads `def` in a module and names written as symbols. It misses `attr_accessor` in `class << row` and in a module, `singleton_class.attr_accessor`, `Module.new { def … }`, `extend` of a library's module, `def_delegator` on one object, and a `def` in a string. `Redefined`, which decides whether a def's own type stands, knows every one of them:

- A name may be answered where a definition of `Redefined.definitions` whose owner the text does not settle gives it, or gives a name the text does not show. A `prepend` and a load of a computed path do not count, as in `ClosedWorld.may_replace?`. Tried in a copy, this takes the 7 false findings of these forms away and keeps the 5 mistakes.
- A class whose instances have a `method_missing` of their own may answer any name. The booted app says so for each class (`instance_method(:method_missing).owner`). The signatures do not: RBS has none for `OpenStruct`, the superclass of a declared class is not followed (`SimpleDelegator` has it from `Delegator`), and `delegate_missing_to` writes it from Active Support's own file.
- A name that the class shows elsewhere in the signature counts as answered: one that a macro made (`def_delegator`), a member of a struct, one of a declared superclass. The checker knows them, and the judgement does not (`TwoNames`): it takes the finding for sure since "the first name is missing", though the name that the checker misses is the other one.

**The call that raises is meant to** (family `expects`). `expect { shown(nil) }.to raise_error`, `_ { shown(nil) }.must_raise`, and the app's own helper that rescues around a block are not on the list of calls that take an exception. In a test, a line that surely raises is there on purpose, so no new line in a test file is sure. Elsewhere a block handed to one of the app's methods is not sure either. A rescue further up, a block that never runs, and `ensure` with `return` are in the family for completeness. A direct call on nil is reported there today too.

**The call reaches another method** (family `reached`). 16 of 17 hold. `OwnNew` does not: `Label.new(order)` is read as a call of `initialize`, though `Label` has its own `def self.new`.

**A way that raises** loses what it asked before. `return x&.a if x.b; raise "no"` marks `a` as asked first, though the run without `b` raises on purpose. `verification/needs_runs` finds it.

## The second head

On 6eb8280ec the six causes above are closed, but for the class with `delegate_missing_to` (`HeldByOwnMissing`), and 94,000 random bodies break no claim. 61 more cases ask three things of it: which classes have Ruby's own `new` (`made`), when a class surely misses a name (`late`), and which blocks are plain (`plain`). Two more families ask for methods of a certain shape (`shapes`) and for values that the checker takes for nil and that are none (`nils`).

`made` and `shapes` hold: no false finding in 19 cases. 18 cases give one, by five causes. With the first three conditions below in a copy, the twelve cases of those causes give none, and the seven planted mistakes stay reported there, three of them inside `each`, `each_pair`, and a relation's `each`.

1. **A definition whose owner the text settles, and that the boot did not run** (`LateReader`, `LateDefine`, `LateClassEval`, `LateField`, `LateAttribute`). `Row.define_method(:planned) { 3 }` in a method gives the name after the app was asked, so no signature shows it. `loose` keeps only the definitions with no settled owner. Condition: a definition counts for a value where its owner is the class or an ancestor, or is not settled. It then costs nothing where the signature shows the name, since the checker refuses nothing there.
2. **A `method_missing` given to an object** (`MissingOnObject`, `MissingIncludedLate`). It answers every name, and the search looks for the asked name alone. Condition: a definition of `method_missing` counts as one whose names are not shown.
3. **An iterator by its name** (`OwnStepByAlias`, `OwnStepByDefine`, `ThenOfPromise`, `MapOfLibrary`, `FetchOfCache`). `alias step attempt` and `define_singleton_method(:upto)` are no `def step`, and a `then` of concurrent-ruby keeps what its block raises. Condition: the checker says that the call with the block reaches a method of Ruby's collections and numbers, of `Kernel`, or of a relation. A list of names is then only the first test.
4. **A `method_missing` that the class has from the boot** (`HeldByOwnMissing`, `HeldByAttributes`). `delegate_missing_to` writes it from Active Support's file. `ActiveModel::AttributeMethods` answers every key of the object's own `attributes`, and `may_answer?` leaves all modules of Active Model out, which is right only for a model. Condition: ask the booted app who owns `method_missing` of the class, and count every owner but `BasicObject`, and Active Model's for a model.
5. **A nil that is an element** (`PlaceInHash`, `PlaceInList`, `LastOfFold`). `state = { row: nil }; state.update(row: order)` keeps `nil` as the type of `state[:row]`. Condition: nil, true, and false are sure where the argument is the literal, a local, or a method's result, and not an element or a parameter of a block. `LazyNeverRun` is left: its block never runs.

A direct call is refused today in all of these where the value's class is asked (`late`, `answers`, `nils` in the family `direct`), so the checker's gap is older than the interfaces. The new line is one more, at a call that had none.

By reading alone, not run: `makers` looks for a `new` in the texts, so one that a gem's module brings by `extend` is not seen. The booted app knows who owns `new` of each class.

What only loses: `row.transaction { }` and `row.with_lock { }` in a body, and a block that calls the parameter again, give no interface, since "the checker reads the line in another way with it".

**One case can hide another.** An `extend` of a module on an object, or any definition with a name that no text shows, leaves no name sure in the whole app, and `binding.local_variable_set(:row, …)` takes the interface of every parameter called `row`. In one app with all cases nearly nothing is reported, true or false. So run the groups apart: `ExtendedObject`, `ExtendDirect`, `MadeFromText`, `ReaderOfModule`, `ReaderOfModuleKept`, `DefOfModuleNew`, `ExtendedByLibrary`, `SingleForwarded`, `NameInConstant`, `MissingInExtended`, `BindingAssigned`, and `SelectAlias` each alone, the family `made` one by one, and in each group a planted mistake that must be reported.

## The third head

On 6baa3534a the 18 false findings of the second head are one, `LazyNeverRun`, and every planted mistake that was reported still is. It also reads blocks that run once (`tap`, `then`, `synchronize`, `transaction`), so a call in such a block is asked for. Family `once` has the cases.

One condition is missing. A `raise ActiveRecord::Rollback` leaves the block of its transaction, through every block and lambda between, and `Needs` gives the jump to the nearest block:

```ruby
Order.transaction { [1].tap { raise ActiveRecord::Rollback if stop }; row.total }
Order.transaction { -> { raise ActiveRecord::Rollback if stop }.call; row.total }
```

The body never calls `total` where `stop` holds, and `row` still gets an interface with `total`. Condition: a Rollback is in sight only where the nearest block, lambda, or def around it is the block of `transaction` itself. Anything else takes the rule away, as a Rollback in a method does now. No case of the app reports a false finding by it, since a nil at a caller leaves the parameter untyped; a caller outside the app is held to more than the code asks.

## The fourth head: overloads

9cd6cd103 writes an overload for the body alone where a body asks for more on some ways, and one overload for each truth of a flag. `overloads.rb` has the cases, and `cases.rb` loads it. Every right call is made twice, once with a record that has none of the methods and once with nil, since those are the values whose refusal the rule can take for sure.

| family | cases | what they try | false findings |
| --- | --- | --- | --- |
| `flag`, `flag_nil` | 96 | a flag left out, false, nil, a variable, an expression, a splat, a keyword splat, a string, 0, in front of the value, behind another optional, handed on, tested by `==`, `nil?`, `blank?`, or `case` | 0 |
| `flag_sure`, `flag_sure_word`, `flag_sure_nil` | 150 | a flag that is true and a body that asks for nothing all the same: an earlier return, a rescue, an ensure that returns, the flag or the value written again in nine ways, a block's parameter of the flag's name, throw, a loop | 0 |
| `body` | 22 | a block that the method ignores, `&nil`, `&:to_s`, a proc, `yield`, a method object, an alias, `delegate`, an override that calls super, `<=>` and `+` that Ruby calls | 0 |
| `overload_wrong` | 10 | a call that surely raises | reported: 7, untyped: 3 |

Steep and scarp agree on `flag`, `body`, and `needs_block`. The 210 cases of the older heads give the same three lines as main (`LazyNeverRun`, `CaughtByCaller`, `FetchDefault`), and `TransactionOfRow`, which is the next point. 17,643 random bodies of `needs_runs` break a claim only by the nested Rollback of the third head, which is still open.

**A method that needs a block** (family `needs_block`; on main too). No method whose signature requires a block in every overload fits `def transaction: (?) -> untyped`, on either checker, and RBS lets `(?)` take no block, so no form of the interface takes both. `may_answer?` says that an Order has no `transaction` that a signature does not show, so the refusal counts as sure:

```ruby
def self.saved(row) = row.transaction { row.save! }
saved(Order.first!)   # Cannot pass a value of type `::Order` as an argument of type `_Needs_transaction`
```

Condition: a refusal is sure for a class only where the class's own definition, with its ancestors, holds none of the methods that the body calls first. Where it holds one, the checker refused its shape and not its absence, and the interface goes.

**Code that only a rename reads.** `sigfactory checked` turns on tests, `db/`, scripts, and Rake files, and the trial reads what the check reads. A right call there with a flag that is no literal is refused, and a refused call has no declaration in the calls document, so its name cannot be renamed:

```ruby
# lib/tasks/labels.rake
detail = ENV["DETAIL"] == "1"
puts Label.shown(customer, detail)   # kind: "error", no method_decls
```

Condition: the trial reads the files of `steepfile_for_renames`, or a parameter takes no interface where a text outside the check calls a method of the name. The measure is one number an app: the calls of kind `error` in that document, without the interfaces and with them.

## The fifth head: a caller that may pass nil

0fe43818a lets nil through (`Interfaces::LET`) where a caller may pass it, in place of taking the interface away. `maybe.rb` has the cases.

| family | cases | what they try | findings |
| --- | --- | --- | --- |
| `maybe` | 79 | `Order.first`, `find_by`, `[0]`, `&.`, an `if` with no else, a memo, a result, an instance variable, a rescue, a splat, a second parameter, a flag, a struct, `method_missing`, a method defined on one object | none, 63 typed |
| `maybe_wrong` | 9 | a class without the methods, nil alone, a number, a text, with a caller that may pass nil beside it | 4 reported, 4 untyped, 1 quiet: nil alone, where another caller may pass nil |

**One line takes every interface of the app away.** `&method(:shown)` in a block's place is refused with the words "as a block-pass-argument", which `REFUSED` does not read, and `refuted` finds no row for the line, so all rows go:

```ruby
[Order.first].each(&method(:shown))   # Cannot pass a value of type `^(::Sigfactory::_Needs_total) ...` as a block-pass-argument of type ...
```

With this line in the shop, `ReceiptPrinter`, `Restock`, `ShippingQuote`, and `ReceiptMailer` lose their interfaces too. Condition: a line that names an interface takes only the parameters with that interface away, and only a line that names none and calls no method of a row takes all of them.

## Run

```bash
export SIGFACTORY=<checkout> SHOP=<booted copy of test/fixture/shop> WRITER=<script that writes sig/interface_parameters.rbs>
ruby verification/interface_callers/run.rb APP [NAMES]
WHY=1 … run.rb APP [NAMES]   # without WRITER: sigfactory's own writer, with its reason for each parameter
bundle exec ruby verification/interface_callers/callers.rb APP
```

Some of the newer cases take the interfaces of every other case away (`MadeFromText`, `DefOfModuleNew`, `NameInConstant`, `SingletonOfOne`), so run those alone.

The counts are from five apps, one for each group of cases. With all of them in one app, `GuardMethod` and `MistakeColumn` print nothing, since the other cases take a type away there.

# Strategies

What FactoryBot's strategy methods give for the name of a factory: `build`, `create`, and `build_stubbed`, and their `_list` and `_pair` forms.

## What the gem ships

The contract writes no signature itself. The gem ships its types (`gives`, each `partial`), and Reflect says what each factory gives (`Sigfactory::Reflect::FactoryStrategies`).

- A call that names a factory by a literal, as `create(:user)` or `create("user")`, gets the record of the factory's build class.
  `create` gives `::User` where the factory keeps FactoryBot's own constructor and to_create and no callback runs after the save, and `(::User & ::User::_Unsaved)` where only the constructor is FactoryBot's own.
  Where an `after(:create)` or `after(:all)` callback runs after the save, `create` gives `::User` on a condition, kept apart from the checked types: the callback gets the saved record, and the type assumes it sets no key or NOT NULL column to nil. `Sigfactory.does_not_hold` with that sentence takes back these types alone.
  `build` and `build_stubbed` give `(::User & ::User::_Unsaved)`: a stubbed record was never read from the database, so a column may still be nil.
  `_list` and `_pair` give an `::Array` of the same. For an untraited list with no block and a literal count from one to four, the signature can give a tuple when the caller unpacks the list immediately.
  A caller that keeps the list can shorten it before reading a position. Such a use keeps the array type for that factory and count. A computed factory name or count can affect several overloads.
  A definition of the list method keeps every count as an array. An override can capture and change the result of `super` without spelling the method name at the call.
  A definition that can replace the strategy, the list method, or `send` takes the type away. The registrar calls `Array.new(amount)` and fills each slot with the result of the strategy. The overload for zero comes first and returns an ordinary array so an untyped count matching the first overload cannot promise any slots. The cap bounds the number of overloads per factory.
- A call that also passes traits gets a type of its own, from what the traits do to the constructor, the to_create, and the callbacks.
  A call that names by a literal only traits that leave the saved record, as `create(:user, :banned)`, gets `::User`, also where another trait of the factory takes the save away.
  Any other call with traits gets what the trait that changes most leaves, and none where a trait of the factory changes the constructor.
- Every other call, as one with a name in a variable, keeps the untyped overload of the method, which comes last.
- The overloads of every factory join into one method type (`partial`), in the order of their text. Each overload takes the calls of its own names only, so the order changes no type a literal call gets.

## What Reflect reads

For each factory the booted app holds, and each of the three strategies whose name still finds FactoryBot's own class:

- The compiled constructor must be the block of `initialize_with { new }` that FactoryBot's `Configuration#initialize` holds, written in the gem's own `configuration.rb`. Ruby's `Proc#==` says so; no text is compared.
- The build class must be an Active Record model with a table, and it and each of its subclasses must answer `new` with Active Record's own, which calls Ruby's.
- `create` gives a saved record only where the compiled to_create is `==` to the proc of `:save!`; where an `after_create` or `after_all` callback also runs, the factory is told apart (`factory_called_back`).
- A call with traits: the same, for the factory with each trait it can name (its own, its parent's, and the global ones), and the farthest of those from a saved record.
  Where some traits stay nearer to it, a value of its own lists them, if the factory with no trait stays as near: the overload takes a call with no trait too.
  A trait that names another trait is in no list. FactoryBot hands a global trait the traits of the first factory that runs with it, so which trait the name finds depends on the order of the run.
  So where a global trait names another, that trait, each trait that names one, and each factory that names one in its `traits:` count as unsaved for create.
  A factory with no trait to name keeps its own outcome: a call of that form then passes only overrides, as a Hash, and a trait the factory cannot name raises `KeyError`.

Any error while asking leaves the factory untyped.

## What it stands on

- The marker lines of `stands_on` in the locked FactoryBot: the method each strategy name makes runs the factory with the strategy; the runner finds the factory by its name and adds the traits; the factory builds with its compiled constructor and build class and creates with its compiled to_create; each strategy's result is the evaluation's object; FactoryBot's own to_create and constructor; with several traits, the last to_create and the last constructor that one set count, else the factory's, and every callback runs.
- The lines of the locked Active Record whose `new` gives a record of the class or of a subclass of it.
- `strategies_conformance.rb` runs in the shop, on a table of its own in memory. It defines factories of its own, runs each strategy, and notes the class of each result and whether it was saved, and what Reflect says of each factory. The contract stands only when it saw the answers in `SEEN`.

## What Lean proves

`Strategies.lean` models a factory by whether it keeps FactoryBot's own constructor and to_create and whether it has an after create callback, a trait as a change to those three, and the run of each strategy as the states the marker lines can give.

- `kind_holds`: for every app and every factory, the kind the contract writes for a call (untyped, a saved record, a saved record a callback may change, or a record that may not be saved) allows every state the run gives.
- `list_kind_holds` proves that mapping the strategy over the indices of a list gives the requested length and the factory's kind at every position when all calls return.
- `traits_that_change_nothing_keep_it`: traits that set none of the three keep the kind of the call without them.
- `named_traits_keep_it`: where the factory alone, and the factory with each of some traits alone, gives no record farther from a saved one than a bound, a call with any of those traits, in any order and number, gives none either.
- `agrees_sound`: the checker that `certify` asks about one run holds each call the conformance made to a state the model's run gives and the call's kind allows.

## What it assumes

- For a factory with a callback after the save (its types alone): no after(:create) or after(:all) callback of a factory sets its record's key or a column the database holds NOT NULL to nil.
- The factories, traits, and strategies the booted app holds are the ones the tests run with: no test file calls `FactoryBot.modify`, `FactoryBot.reload`, or `register_strategy`, or defines a factory outside the definition files.
- No class of the tests defines `build`, `create`, or `build_stubbed` ahead of `FactoryBot::Syntax::Methods`.

Every type it gives is a model's own, which the conformance sees.

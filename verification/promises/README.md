# Types written as promises

A person or an agent writes `(::User) -> void` for `def notify(user)`.
Nobody derived that type. It is a promise: nothing but a User arrives there.
So is `@user: ::User`: no read of the variable gives anything else.
[Promises.lean](Promises.lean) says when such a promise is true.
It lists, from the text alone, the places where a promise can break, and proves that the list is complete for every run of its model.

## What is proved

- `first_break_is_listed`: in every run, the first event that breaks a promise is at a place of the list. A run that raises, or that never ends, counts too.
- `holds_under_the_list`: a run that keeps the promises at the listed places keeps them everywhere. The list is then a finite set of premises, each with a name and a place, and closing a leak takes one away.
- `closed_is_true`: with an empty list, every promise is true in every run.
- `a_line_stands_on_its_part`: to trust one line, take any part of the lines that holds it. The list for that part alone is enough, so a place outside it is no premise of the line. Two parts can give two lists for one line, and either will do (`two_ways_to_trust_a_line`).
- `a_variable_holds_its_line`: at each moment of a run that keeps the promises at the listed places, each variable that was written holds what its line says.
- `a_check_closes_the_call`: a check around the argument, as `raise unless User === user`, takes the argument off the list. It puts nothing on the list where Ruby's own method answers the check and the class promises no variables of its own. The next sections say when that is so.

## What is a leak

| Place | When it is on the list |
| --- | --- |
| A call that may run the method | Its argument has no type or one that does not fit. The name may be computed (`send`), and code that nobody read counts as a call of every promised method |
| The end of a method | The type of the body is unknown, or does not fit the promised result |
| A value with a signature of a library | The signature is taken, and nothing here shows that it is true |
| A check | An object that is asked may have an `is_a?` or a `===` of its own, which can say yes of any value. Or the object may be one that `initialize` did not finish |
| A write of a variable | The value has no type or one that does not fit. The name may be computed (`instance_variable_set`), the write may stand in a class below or in a module, and code that nobody read counts as a write of every promised variable |
| A read of a variable | It may come before the first write, and nil is not promised |
| A call of a method that finds a variable written | Here it may not be written yet |
| The end of a method that is said to write a variable | It writes it on some ways only |
| `new` | `initialize` may leave out a variable that each finished object is said to have |
| Code that nobody read | It may define or replace methods, or take a variable away (`remove_instance_variable`) |
| A push through any alias of a list | The incoming class may lie outside the element type (`fills_complete`, `needs_fill`) |
| A hash assignment | Its key or value can break a separate promise (`hash_complete`, `needs_hash_key`, `needs_hash_value`) |
| An argument at any position | That position may receive a different class (`arguments_complete`, `needs_second_argument`) |
| A yield or the block's return | The offending value can travel in either direction (`block_complete`, `needs_yield`, `needs_block_result`) |
| A parameter read after a raising check | Every checked value fits until the next write (`reads_after_entry`, `needs_unchanged_input`) |
| A body and its guard class | Dispatch can skip the check, or a short name can resolve to another class (`entry_dispatch_complete`, `entry_singleton_witness`, `needs_other_body`, `needs_constant_lookup`) |
| A tested field read | A truthy value can still have the wrong class (`tested_read_complete`, `needs_tested_read`) |
| A write to a class variable | A later write can break the type of the shared slot (`class_variable_complete`, `needs_class_variable`) |

For each of these kinds, the file has a program and a run that breaks a promise there first (`needs_...`). So a list without one of them would be wrong.

## What happens after a collection is handed on

A caller can keep a second name for a list and push another value later.
`Flow.later` first pushes a value of class 2 on list 8. It gives local 9
the same list and pushes an outside value through 9. With class 3 as that
input, `shared_items` proves the contents of 8 are now `[2, 3]`, even
after rebinding 9 and writing through it again. The only leak is the
second push. Dropping that place leaves an empty list of leaks and an
actual violation.

`Flow.run` records transfers in order. `Flow.leaks` sees the operations
and initial identities but never the outside input values. `Flow.complete`
covers every bad transfer. `first_break_in_combined` combines this result
with the original theorem for any interleaving whose two projections are
valid runs. The translation must supply the object identities, class
variable owner, argument positions and block boundaries. It must also
expand subtypes into the sets of allowed classes. The proof does not
derive those facts from Ruby.

`Flow.ifRead` tests the very value being passed. Nil and false are classes
0 and 1. A later read after a possible write needs a fresh source. The
model records hash writes and the values crossing a block boundary. It
does not execute arbitrary block bodies or prove that keys remain stable.

## A line with no leak of its own is not yet true

~~~ruby
def notify(user) = log(user)   # promised: a User
def log(user) = nil            # promised: a User
notify(JSON.parse(text))
~~~

No place names `log`: its one call hands on what `notify` promised.
A Guest arrives there all the same, because `notify` leaks (`its_own_places_are_not_enough`).
Count the leaks of a line together with those of every line that its places take a type from.
Lines may lean on each other in a circle. That is sound where the whole circle has no leak (`a_circle_closes`).

## Variables

~~~ruby
class PagesController
  before_action :set_user
  def show = notify(@user)                      # notify takes a User
  def set_user = @user = User.find(params[:id]) # @user: a User
end
~~~

A variable gives nil before its first write.
So the read in `show` is a leak of `@user: ::User`, unless `set_user` ran on the same object before.
The model keeps objects apart for this: each has its variables, and one that was written stays written until code that nobody read takes it away.
Four more lines say when a variable has a value:

| Line | What it says |
| --- | --- |
| `leaves` | `set_user` has written `@user` when it comes back |
| `ready` | `@user` is written when `show` starts |
| `full` | A finished `Desk` has `@user`, since `initialize` writes it |
| `whole` | `show` runs on finished objects alone, and not in the middle of `initialize` |

These are promises like the others, and each has its place on the list.
A tool can try them: a wrong one is on the list, at the call that shows it.
That takes the call to be in the program. `ready` for a `show` that nothing here calls has no place on the list, and takes the read off it all the same. So each way that a library has into the code has to be written as a call (see the table below).
With `leaves` and `ready`, the program above has one leak left, the signature of `User.find` (`a_callback_closes_the_read`).
With `full` and `whole`, a class whose `initialize` writes the variable has none for its reads (`initialize_closes_the_read`).

While `initialize` runs, self has its class and may lack variables.
`log(self)` ahead of the last write hands on such an object, and is listed (`an_unfinished_object_is_listed`).
`User === value` asks the class alone, and an object from `User.allocate` or from YAML passes with no variables. So the check stays listed where the class has a `full` line (`a_check_does_not_finish_an_object`).
Where it has none, no line is broken: each read of such a variable is listed as one that may give nil. What a library keeps in variables of its own, as `@attributes` of a record, has no line here, and the signatures of that library stand on it.
A model of Active Record is the common case. `new`, `create!`, and `becomes` run `initialize`, and `Person.find` does not: a variable that `initialize` writes is nil on the record that it gives (8.1.4.1). So `full` is false for a model whose records are loaded, and that is part of what the signature of `find` has to say. Write such a variable in `after_initialize`, which runs for both.

These forms are not made up. In the 78 variables that the Ruby files of Writebook use (at 45422f2, tests and templates left out), counted from the syntax:

| | |
| --- | --- |
| Reads | 117 |
| Behind a write in the same method, as the lines stand | 16 |
| Of a variable that only another class or module writes, as a concern | 34 |
| Of a variable that a library writes, as `@template` | 5 |
| Writes by a computed name | 1 |

So the order of calls decides most reads, and types that look at one method alone leave them open.
Some callbacks write on some ways only: one leaves `@client` nil for its own command line client, on purpose. There `::Client?` is the true line.


The call and a read inside the method are separate events. A check at
entry leaves the call unchanged. The reports count parameters stopped at
entry separately on stderr. In `Flow.enter` a failed test raises before
the body reads any value. Success preserves the entire input list, with
each class in the written type. Apply this result separately to each input
in a sequence of initial checks. Passing an earlier check reads only its
own argument and leaves the next input unchanged. An exception message
runs only on rejection. The translation assumes that inspecting the rejected
argument cannot publish it, that no default uses the input earlier, and
that class tests, raise and Array iteration have their ordinary behavior. It applies only
to this definition. Before relying on it, the report checks for competing
definitions in scripts and tests as well as checked files. An unresolved
parent or module host can still supply a competing body. Later writes and possible changes to the array need
their own checks. A class test alone cannot establish a saved record.

A raising check can protect a read only in the body that runs. Suppose
`Desk#take` checks `Parser === item` before using `item`. A subclass can
override `take` and read the argument directly. Even in the original
body, `include JSON` can make `Parser` refer to `JSON::Parser`. Writing
`::Parser` selects the top-level class but leaves the override to inspect.

`Flow.EntryChoice` pairs the body with the classes its check accepts.
An absent check passes all arguments. `entryLeaks` lists the choices
that can pass an argument outside the written type. If the actual choice
is among the candidates, any bad read immediately after entry has a
listed choice. Conversely, for each listed choice one argument suffices
to exhibit a violation in the model. The model allows arbitrary inputs.
Translation must supply every possible body and lookup, and it may supply
extra ones. The report can therefore retain a warning even when no caller
in the program reaches that choice.

## Which check closes a leak

`is_a?` is a method, and the value answers it.
A Guest with `def is_a?(type) = true` passes `raise unless user.is_a?(User)` and arrives (`needs_question`).
The forms rest on different things:

| Check | What must be true for it to close the leak |
| --- | --- |
| `user.is_a?(User)`, `kind_of?`, `instance_of?`, `user.class == User` | No object that may come here answers that name in its own way. Where the value has no type, that is every class of the process (`asking_the_value`), one that answers in `method_missing` included |
| `User === user`, `case user when User`, `user in User` | `User` answers `===` with Ruby's own `Module#===`. That is one object and not every class (`asking_the_class`) |
| `Module.instance_method(:===).bind_call(User, user)` | Ruby's method was there when this line took it, and `bind_call` is Ruby's own. A `===` of `User` does nothing to it |

So `User === user` is the check to write, and its premise can be asked of one class:

~~~ruby
ruby = Module.instance_method(:===)
Kernel.instance_method(:method).bind_call(User, :===).unbind == ruby && ruby.source_location.nil?
~~~

`Kernel`'s own `method` is asked, since a class can have a `method` of its own.
The answer is false for a `===` on the class, on a class above it, or in a module that `User` extends.
It says what the process holds now. A `def`, an `alias`, or a stub of `===` that runs later, and a refinement of it in the file, have to be found in the texts. A refinement changes `case` and `in` too.
So does another value of the constant: `User === user` asks what `User` holds when the line runs, and after `remove_const` and `User = Guest`, or a stub of the constant, a Guest passes while the class that was asked before still answers as Ruby does.

In real libraries both occur. This is what Active Support 8.1.4.1 gave on Ruby 3.4.10:

| | `is_a?` | `===` |
| --- | --- | --- |
| `5.minutes` for Integer | true | false |
| A time with a zone for Time | true | true, since Active Support gives Time a `===` of its own |
| A `DeprecatedObjectProxy` around a User for User | true | false |

A model of Active Record 8.1.4.1 answers `===` with Ruby's own method.

Three more things have to hold for any of these:

- `raise` is Kernel's own on the object that runs the check. With a `raise` that returns, every value goes on.
- The value that was checked is the one that is read later. So check a local or a parameter that nothing writes afterwards (see `eval` and the like below).
- `|| user.nil?` asks the value again, and an object with `def nil? = true` passes. `NilClass === user` asks the class.

A check is about one value. `raise unless User === current_user` followed by `notify(current_user)` calls the method twice, and the second call may give a Guest (`asking_a_call_closes_nothing`).
The same goes for `@user`, which any call in between may write. Take the value once:

~~~ruby
user = current_user
raise unless User === user
notify(user)
~~~

A check at the head of a method closes no call. The Guest arrives, and then the method raises. It gives a type to the reads below it, in that one def: a method of a class below has a body of its own.

## What is assumed

The proof does not assume that the list is complete: the runs are defined with neither the promises nor the list. It does stand on this:

- **The translation.** That a Ruby text is the `Program` of the model is trusted, and so is the table of which class answers which name with which method. No translator writes this form today, and nothing in `lib/` reads this file.
- **The types.** `typeOf` is a small checker of the model and not Steep or scarp. A type that those give, and that this one would not, is a premise.
- **Limits of the original expression language.** A method has one parameter, and a local is written once. There are no blocks and no threads. A type says the class of a value and nothing about what a list holds. A test of a variable (`if @user`) says nothing of the next read.

A translator has to keep to these forms, since the proof cannot see where it does not:

| Ruby | In the model |
| --- | --- |
| Each way in from outside: an action, a `rescue_from` handler, a job, a method of a helper or a template, a public method that others call | A call in the main program, with an argument and a receiver of no type unless their types are shown, or an `unread` there. Without it, `takes`, `ready`, and `whole` are asked at no call. An action comes through its callbacks. A `rescue_from` handler runs on the same controller after any beginning of the callbacks and the action, so it is the handler of a `rescue` around them |
| Code that nobody read, and a library method that may call back | `unread`. A plain call does nothing to the program only where no row of the table answers it |
| A second name for a method, as with `alias` | A row for each name, with the same def (`another_name_is_listed`) |
| A name that the class lacks, where it has a `method_missing` | A row for the name with the def of `method_missing`, whose own calls are then listed (`another_name_is_listed`) |
| `public_send(:notify, x)`, `method(:notify).call(x)`, `instance_method(:notify).bind_call(desk, x)` | A call of `notify` by name, or by any name where the text does not show it. For `bind_call`, a name of its own that gives that very def, as for `super`. A method object that goes elsewhere is an `unread` at the place that takes it |
| `define_method`, `class_eval`, `prepend`, a `def` that runs later, in code that was read | A row for each def that may ever answer the name, beside the first, from the start. Each such def has the line of the name, so its result can leak. Where the name or the class is not shown, `unread` |
| `include`, `extend`, or `prepend` of a module | Rows in `answers`, from the start, for the methods it brings, for each class whose object may ever get it. A row in `above` only where each object of the class has the module for all its life, as with an `include` in the body of the class: such a row says so of every object (`a_row_above_is_for_every_object`). For a module that comes later or to one object, as `Guest.new.extend(Loud)`, there is none, and so no Guest fits a line that says Loud. Any question about such a module may then say yes of a Guest: `Loud === value`, `value.is_a?(Loud)`, `case value when Loud`, `rescue Loud`. As a `check` it would raise where Ruby goes on, and the calls behind it would be missed, so it is an `outer` value, and a branch of its own with all that follows. Mixing in runs `included`, `extended`, or `prepended`, and a class below runs `inherited`: a call of the hook there, or `unread`. Where the object or the module is not shown, `unread` |
| A def on one object: `def guest.quiet`, `define_singleton_method` | A row for the class of the object, beside the def that the class has |
| `return value if test` | A `branch`: the value in one arm, all that follows in the other, so both are ends of the def. A def with a `return` that has no such form, as one in a loop or in an argument, runs as `unread` |
| A check | `check` with the object that is asked. The table then needs each `is_a?` and `===` that any class has, those of the libraries too. The check gives on the value that it asked, and a second `current_user` or `@user` after it is a call or a `read` of its own. A `===` that asks the value again, as `other.is_a?(self)` does, is a check that asks the value |
| `raise` on an object that has a `raise` of its own | A plain call, so what follows still runs |
| A method in the table with no text, as one written in C | Nothing to do: it runs as `unread` |
| A def where a local can change out of sight: code that gets its Binding (`eval`, `binding.local_variable_set`), a write in the body, the `rescue`, or the `ensure` of a `begin`, a loop, a second write | Each read of the local is an `outer` value with no type. `unread` does not write a local |
| A method that a refinement gives, where the file has `using` | A row for its def beside the first, as for `define_method` |
| `box.user = value` | A call of `user=`, and then the value itself: Ruby gives `value` and not what the def gives |
| `instance_eval`, `instance_exec`, `class_exec` | The block runs on another self. Model the change of self with `unread` |
| `User.new(x)` | `new`, where `new` is Ruby's own for that class. Else a call of the `new` that the class has. A constant that some text gives another value, a stub of it in a test included, may name another class: a `branch` for each, and `unread` where they are not shown |
| `new(x)` in `def self.build`, `page.class.new(x)` | A `branch` with one `new` for each class it may be, those below included, since each may have an `initialize` of its own. Where they are not shown, `unread` |
| An argument that the call leaves out | The default as the argument of that call, or an `outer` value with no type where it reads the object |
| `rescue` | `rescue`, with the body and the handler. The handler may start from any point of the body, with what was written up to there |
| `catch`, `throw` | A `throw` is a raise that a `rescue` lets by, as any raise in the model may be. The `catch` is the `rescue` that ends it, and its value has no type (`a_throw_passes_the_rescue`) |
| A loop, `retry` | A def on the same object that may call itself |
| `ensure` | The clause stands behind the body, and again in a `rescue` in front of a raise. A clause with a `return`, or a `break` or `next` that leaves it, ends the raise: a def with one runs as `unread` |
| `@x`, `attr_reader`, `instance_variable_get(name)` | A `read`, of any variable where the name is not shown. `defined?(@x)` and `instance_variables` are values with no type |
| `@x = value`, `attr_writer`, `instance_variable_set(name, value)`, `a, @x = pair`, `rescue => @x` | A `store`, of any variable where the name is not shown |
| `@x += value`, `@x &&= value` | A `read`, the call or the test, and a `store` |
| `remove_instance_variable`, also in code that was read, as to reset a memo | `unread` |
| `@x` in a class body or in `def self.name` | A variable of the class as an object, which has a class of its own in the table. `@@x` is not in the model |
| A library that writes a variable of the object, as Rails does with `@template` | A `store` in the main program ahead of the code that reads it, or `unread`. If neither is there, the read is listed |
| A template that reads `@user` | The view is another object. Rails copies the variables, so a `store` on the view of a `read` on the controller |
| `before_action`, `after_action`, `prepend_before_action` | A def on the controller for each class and action, that calls the ones that run there, in the order Rails has them. A condition is a `branch`, and so is a callback that stops the request |
| `skip_before_action`, also in a class below | The def of that class and action has no such call. So the `ready` of an action that both classes run needs the callback in both |
| `around_action` | The code ahead of its `yield`, a `branch` that holds the rest of the chain, since one with no `yield` stops the request, and the code behind it. Such a callback may write the variable again |
| A callback of a model, as `before_save` | A call in what `save` does. `throw :abort` in one leaves out the rest and the save, and `save` comes back with false, so what they write is not there. The whole chain stands in a `rescue` |
| `User.allocate` | `made`. It has its class as its type only where the class has no `full` line |
| `dup`, `clone` | `made`, a `store` of each variable from a `read` of the first object, and the call of `initialize_dup` or `initialize_clone`, which a class may have of its own. Ruby's own calls `initialize_copy`. Else `unread`, whose value has no type |
| `Marshal.load`, `YAML.load` | `unread`: such an object never ran `initialize`, and its variables hold anything |
| `super` | A call by a name of its own. For each class of the object, the table has a row for each def that may come next in the ancestors of some object of that class, its singleton class included, now or later. After `guest.extend(Loud)` the `super` of Loud runs the def of Guest, though Loud is not in `Guest.ancestors`, and a module that comes later changes which def is next for the classes below too. `above` says nothing of that order. With `prepend M` in `Sub`, both `M` and what `Sub` inherits from are above `Sub`, and yet the `super` of `M` runs the def of `Sub` |

A future translation must connect block execution and repeated field reads to the transfer history.

## Can a test discharge a premise?

[PairedEvidence.lean](PairedEvidence.lean) separates four questions.

* **Which calls count?** For every type to transfer, the source observations must
  cover the target observations (`transfer_iff`). Removing test calls is safe for
  production only if the remaining analysis still covers production. Check for
  redefinitions and shared state. An unread entry point stays open.
* **Which inputs are possible?** An example supplies a lower bound. Even if it
  is a genuine production input, it cannot narrow the upper bound by itself
  (`between`).
* **Which branch passed?** Suppose one branch returns nil and a setting selects
  the class returned by the other. A passing assertion that excludes nil can
  constrain the second branch (`branch`). This requires honest dispatch and
  preservation of membership across the two settings. A conditional finding
  supplies no unconditional signature.
* **Which failures would a test expose?** For each possible first violation at
  a listed place, either keep the premise or show that some test must fail
  (`monitored`). The test may differ across violations. There is no obligation
  after an earlier violation. Keeping every premise recovers the original
  guarantee (`allListed`).

The branch structure and the location of a call can be read from source.
Whether an assertion runs, uses the intended implementation and propagates a
failure needs separate evidence. A mutation detected by a test establishes
one case. A finite suite can miss an arbitrary violation on an unbounded
domain (`missed`). A separate argument covering the possible cases is essential.

## When one premise covers another

[PremiseCoverage.lean](PremiseCoverage.lean) models a premise as a check on
each event of a finite run. By `coverage`, a premise can be dropped exactly
when every possible run that breaks it also breaks a retained premise.
The two failures can occur at different events. Conversely, one possible
run that breaks only the proposed removal rules it out even if all other
premises are kept (`indispensable`). A table of isolated events alone
does not establish that those runs are possible.

For example, suppose every method name an app gives a library appears in
the app's text. To check that a library calls public app methods only by
names written in either text, it then suffices to check names from other
sources (`remainingCalls`). A library could still assemble a name from
parts and call a method the app defined dynamically with `define_method`.
That case is why the second check remains.

## Which checks can be omitted for one use?

The following results use the models in [Promises.lean](Promises.lean).
They do not infer that two Ruby expressions carry the same value.

### Compare two sets of lines on the same plan

[FlowImplication.lean](FlowImplication.lean) gives an exact finite test
(`finiteTest`) for whether every input keeping one set keeps the other.
Group all transfers by input index, including repeated uses across slots.
For each index, keep the classes that pass **every** check in its group.
If a group has no choice, the first set is inconsistent. Otherwise each
group's choices must be included in the corresponding second set.
The cutoff includes nil, false and a fresh class above both sets of lines.
Higher classes behave like that fresh class. This works because a transfer
consults at most one input and the plan does not branch on its value.

For example, an argument restricted to class 2 covers a yield of the same
input accepting 2 or 3. The reverse fails. So does forwarding a different
input (`Forward.strict`). A shared variable name alone does not establish
a shared input.

### Check an instance variable at a read

[LocalRead.lean](LocalRead.lean) follows a fixed sequence of writes
and removals up to the read, using object identity and field name.
`exactRead` checks the last update or the incoming value. Removal gives
the unset observation, nil. For a stored object, each field required by
its class must still be present **at the read**, even through aliases.
A wrong value overwritten before this read need not pass. Any earlier read
needs its own check. With an arbitrary incoming store, `anyStart` proves
that an update of this location and success from the empty store are
necessary and sufficient.

The history needs receiver identities, which the event log alone omits.
`realizable` constructs these updates in the model of unread code.
The result does not certify a global invariant on every write.

### Carry checks across boundaries

[Forwarding.lean](Forwarding.lean) uses the original argument, result,
store and block argument checks. For checks of one observation, intersect
the allowed classes and collect the required fields. At the destination
each possible class must fit, and each required field must be established
on the way or required at the source and preserved (`between`).
`collapse` composes any nonempty sequence of such steps.
`fromRead` connects a local read to a later check.

For example, an argument allowing 2 or 3 and a result allowing 2 or 4
jointly imply class 2 when they describe the same observation.
Neither check alone suffices (`Example.intersection`).
The equivalence ranges over all observations satisfying the stated path
guarantees. Using it for a program requires evidence for those guarantees,
including class identity and the effects of intervening calls.

## What a checked call adds

[CheckedCall.lean](CheckedCall.lean) gives the exact condition under which
a call with a checked argument adds no place except a receiver readiness
check to the places already listed for the receiver and argument.
The result concerns the list, so a place already on it stays there.

When the question and target argument places are fresh, `fresh` gives
three necessary and sufficient conditions.

- Ruby's own method answers the check. For a class object, only descendants
  answering this particular name can add targets (`classReceiver`).
- The argument already has a known type in the model, or every class the
  check admits has no required fields. A class test alone cannot prove
  that an object finished initialization.
- At each possible target, the checked type fits the parameter, if declared.
  Other methods impose no condition. An Admin can go to a parameter of
  type User even if another method takes only a Guest.

`localCall` suffices without freshness. For repeated places, `checked`
also accounts for checks already listed inside the receiver or argument.
`original`, `originalValue` and `originalClass` recover the statements of
`a_check_closes_the_call`, `asking_the_value` and `asking_the_class`.

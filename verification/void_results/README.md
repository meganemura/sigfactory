# When is `-> void` right for a method of the app?

`void` says that nobody reads the value. It never names a wrong class. It is wrong in two ways: the claim is false, or the checker refuses a line that runs, because some place reads the value after all.

Ruby 3.4.10, Rails 8.1.4.1, Steep 2.1.0 and scarp, on 89a7d7637. Three scripts, each says how it runs:

- `rails_drops.rb` hands Rails a method in 61 places and gives it another value each time: nil, false, true, and an object that raises on every call. A place that answers the same four times drops the value.
- `positions.rb` puts a call of a void method in 76 places of a body and prints what the checker says more than for an untyped one.
- `handed_objects.rb` hands an object whose methods are all void to the library in 49 ways.

## What Rails does

Drops the value (50):

- a controller's action, `before_action`, `after_action`, `around_action` with their prepend and append forms, `rescue_from with:`;
- every callback of a model, `validate`, `set_callback`, `after_commit` and its forms, `after_rollback`;
- a job's `perform` under `perform_later`, a job's callbacks, the block of `discard_on`;
- a mailer's action, `before_action`, `after_deliver`;
- `define_callbacks` without a terminator, a setter called with `=`, `initialize`, `inherited`, `included`, the block of `each`.

Reads it (10):

- an action, by an `around_action` that uses what `yield` or its block gives;
- `if:` and `unless:` of a callback and of a validation, `layout :m`, `helper_method`, `default_url_options`, `validates ..., inclusion: { in: :m }`;
- `perform`, by `perform_now`;
- a callback of `define_callbacks` with a `terminator:` of its own.

`skip_before_action :m` names the method and never runs it.

## What the checkers say

Steep and scarp say the same in all 125 lines. They are quiet in every place that the rule calls dropped: a statement, a branch, a modifier, `rescue`, `ensure`, a loop, the end of a def that is void.
They refuse a receiver, an argument, `!`, `==`, `nil?`, `&.`, and a local that is read later. A test gives a hint that a branch cannot be reached.
They are quiet where the value goes on without a word: `@a = m`, `[m]`, `{ a: m }`, `"#{m}"`, `yield m`, `return m, 1`, `m and return`, the end of a block. The rule has to call these reads itself, since a later line reads what they hold.

An object with a void method stands for an interface whose method gives `untyped`, `void`, or `top`, so an interface that sigfactory writes from a body is met. It does not stand for one that names a class: 21 of the 49 lines are refused, such as `IO.copy_stream("a", log)` where `write` is void, and `puts(money)` where `to_s` is.

## Conditions

1. **An entry is no way around the reads.** That Rails drops an action's value says something about one caller. The other occurrences of the name are asked as for every method: `return unless show`, `def update = create`, `super` whose value is read, `perform_now`. By name alone `create`, `new`, `update`, and `perform` are read everywhere, so for an entry the occurrences that count are the calls on self in its family, `super` in a def under it, a symbol of the name, a computed send, and for a job `perform_now` and `new.perform` on its class.
2. **An action is read by every `around_action` that uses its value.** Such a callback, a block or a def with `yield`, drops the value only where `yield` or `block.call` is itself dropped. A def that ends in `yield` hands it on to Rails, which drops it. An override of `process_action` or `send_action` counts the same way.
3. **The macros are a closed list, and each is Rails' own.** The name is on the list, the receiver is self, and the class descends from the Rails class that defines the macro. A macro of a gem or of the app with the same name is not. `if:`, `unless:`, `in:`, `with:` of `validates`, and `layout` are reads. `skip_*` is neither.
4. **A position is dropped only by the list.** Anything else is a read, `{ show: }`, `show and return`, a memo, and the end of a block among them. The block of `each`, `tap`, `transaction`, and `respond_to` can come later, each with its own reason: `transaction` and `then` give the block's value.
5. **A name that an interface of the loaded signatures declares with a value keeps `untyped`.** `write`, `read`, `to_s`, `to_str`, `to_ary`, `to_proc`, `to_path`, `===`, `<=>`, `call`, `rand`, `dump`. The library calls them by that name on an object it is handed, and no text of the app shows it. The list is read from the signatures, not written by hand.
6. **`define_method`, `Struct`, and `delegate` make methods of a name too.** One of the same name in the family, with no def to read, keeps `untyped`.

A setter called with `=`, and `initialize`, give a value that nobody can read except by `send` or `super`. They can have `void` with no look at the callers but those two.

## The built rule

`lib/sigfactory/void_results.rb` of b1ea43090, behind `SIGFACTORY_VOID_RESULTS=1`, off by default.

- `built_reads.rb`: 73 plain Ruby texts where some code reads what a method gives, each run with two values. 54 are read and kept, one is dropped and `void`, 18 are read and `void`.
- `built_shop.rb`: 24 methods that a booted Rails calls, 19 actions among them. The ways that `around_action`, `process_action`, `send_action`, and `super` read an action all keep it. 10 methods are read and `void`: 7 actions, 2 jobs, 1 route constraint. `process_action` and `send_action` keep every action of the app, so run it with `WITHOUT=process_action,send_action`.

The 28 have seven causes. Each has one condition that closes it.

1. **A `return` in a block is a read.** In `lambda { return shown }`, `define_method(:told) { return shown }`, and `define_singleton_method` the `return` leaves the block, not the def around it. Only `->` is taken so today.
2. **A text that is run is read by its words, wherever it is written.** Only a plain string given straight to `class_eval` is read. `class_eval "def #{name} = shown.to_s"`, a heredoc with a value in it, a constant, `+`, `join`, and `ERB.new` are not. Where the app hands `eval` and its like anything but a plain string, each word of each string of the app is a read.
3. **A name that is put together counts on every receiver, and in every form.** `"sho" + kind`, `"sho" "wn".to_sym`, and `alias_method(:told, "sho#{kind}")` in a def pass, on self and on others. A computed name whose spelling the text bounds blocks the names it can spell. One with no bound, such as `instance_methods(false).each { row.public_send(_1) }`, blocks each method the receiver may have.
4. **A def is known by its offset, not its line.** Two defs on a line take each other's place.
5. **An action is read by a call with no argument on any receiver that may be the controller.** `page.act`, `me = self; me.act`, `tap { |page| page.act }`, `controller.send(:act)`, and `controller.method(:act).call` pass, since a receiver counts only where its text says "controller", and a symbol never does. An action takes no argument, so `Order.create(name: "a")` cannot reach it and needs no look: the condition costs a call such as `x.show` whose receiver has no type.
6. **A job is asked what its `around_perform` does with the value**, as an action is.
7. **A place shows something about a method only where it can reach it.** `OtherNamed.matches?(1)` drops its value, and `NamedMatcher.matches?(request)`, which the routes call, turns `void`. The rule leaves a method alone that nobody names, and a call of another class's method of the name must not end that.

## The built rule, second head

abc03c686 closes the seven causes: `built_reads.rb` keeps 72 of 73 and voids the one that is dropped, and `built_shop.rb` has no MISS. `built_bounds.rb` asks 42 texts of its new bounds (visibility, the number of arguments, a parameter whose callers spell a symbol). 37 are kept. The five that pass have three causes.

1. **A protected method is read on another object.** `def higher?(other) = other.shown` runs where `shown` is protected, in a def of the same class. The bound takes protected for private. It is a common form, and the name is written out, so the checker refuses `other.shown.upcase` once `other` has its type. Condition: only a private method is out of reach of a call with a receiver.
2. **Keywords go into a last parameter.** `shown(a: 1)` and `shown(**h)` call `def shown(more)`. They count as no argument. Condition: keywords count as one argument more, or none, where the def takes no keywords.
3. **A computed name after all**: `public(*private_methods(false))` on the object's own class, and `binding.local_variable_set(:name, ...)` in the def.

`hidden_reads.rb` asks what a computed name costs. 25 ways to read the value without a call the checker follows, on Steep and scarp: `send`, `public_send`, `method`, `instance_method`, `&name`, a text that is run, an untyped receiver. 23 are quiet with `void`, since each gives `untyped` by its own signature. The two that are refused write the name in a block of `instance_eval` and `instance_exec`, which the rule reads as a plain call. So a computed name makes neither a false type nor a false finding, now or when its receiver gets a type. What it makes untrue is the sentence "no code reads the value".

## The built rule, third head

534eda6ea lets a computed name say nothing, and only a private method is out of reach of a call with a receiver. `built_bounds.rb` now has a caller that uses what `go` gives, since the rule may say with right that nobody reads `go` where no text does.

- Every text that spells the name keeps `untyped`: the three protected ones, and both with keywords into a last parameter.
- What is void and read all the same computes the name: 17 texts of `built_reads.rb` and 30 of `built_bounds.rb`. No checker sees a value there (`hidden_reads.rb`).
- `built_shop.rb`: 22 rows, no MISS.

## Actions whose name is also data, and migrations

778782aae takes a symbol of an action's name for data, unless a call on its list takes it for a method. That leaves the value of an action unread by the text where it was read by a guess before. Three scripts ask what the text still shows.

- `argument_shapes.rb`: 14 lists of parameters against 20 lists of arguments. 163 pairs run the action, and none of them leaves it void.
- `migrations.rb`: 15 migrations run both ways in Active Record. Three are read and void.
- `named_actions.rb`: 52 controllers in a booted shop, each with a line that names its action. 21 are read and void, 24 are read and kept.

None of them brings a line of `sigfactory check`: with and without the switch the 52 controllers print the same 59 lines, since each of these calls gives `untyped` by its own signature. So no type is wrong. What is untrue is that nobody reads the value, and each time the text shows the reader. The 24 have five causes:

1. **`if:` and `unless:` with the action's name, away from the line of a macro on self** (4): in a constant that a macro takes by `**`, on `base` in `self.included`, in a method that a class is extended with, and on the controller's name from outside. Condition: a pair `if:` or `unless:` with the name counts wherever it is written, unless self or the receiver is a class that the action's class has nothing to do with.
2. **A macro of a library, or of the app, that is on no list** (4): `rate_limit by: :act`, `delegate_missing_to :act`, `watch :act` with `send(name)` in the macro, of the class itself or of a concern. Condition: in the body of a controller or of a module, a symbol of the name handed to a call on self is a read, unless the call is known to drop the value or to take the names of actions (the callbacks, `only:`, `except:`, `skip_*`, `render`, `redirect_to`, and `rate_limit with:`, `allow_browser block:`).
3. **A name that the app's own code runs** (8): `keep(:act)`, `%i[act].each { public_send(_1) }`, a constant, a local, a keyword, `%w[act]`, and an object that is handed the page and the name. Condition: where a def or a block of a controller, or of a module, calls `send`, `public_send`, `__send__`, or `method` on self with a name that is no literal, the symbols of the names in the same file or in the files that call that def count again.
4. **Ruby's own calls that take a name** (3): `:act.to_proc`, `to_enum(:act)`, `enum_for(:act)`. They belong on the list beside `method`.
5. **A constant that hands a call on** (2): a class or module whose own `method_missing`, or `delegate_missing_to` in `class << self`, sends the name to the page. `Current.act` is then a plain call of the action, and its value is read. Condition: a constant counts as a class only where no text defines `method_missing` or a `delegate_missing_to` on a singleton.

And for migrations: `revert` runs the block that calls `change`, so an app's own `revert` may read it, as an own `exec_migration` may. An own `exec_migration` or `process_action` that runs the way by its name (`keep(public_send(way))`) reads it with no `super`. Condition: `revert` joins the two names, and an own def of one of them has to hand the value of `super` on.

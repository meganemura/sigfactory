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

# Attack on the promise leak list

These notes try to break the claim in `verification/promises/`: a type
somebody wrote is true once its listed leaks are closed.

The Lean file `Promises.lean` compiles with Lean 4.36.0. The theorems
named at the end of that file depend only on `propext`,
`Classical.choice`, and `Quot.sound`. The breaks below are about the
step from Ruby to that model, and about one Ruby sentence in the
README.

Each program is run with `ruby` on Ruby 3.4.8. The class names are
invented.

## Unacknowledged: `is_a?` is a method

The README says:

> `raise unless user.is_a?(User)` on the argument takes the call off the list.

`a_check_closes_the_call` proves that for the model's `check`, which
asks the class table. Ruby asks `is_a?`, and `is_a?` can be redefined.

`ruby verification/research/grok-4-7-high-promises/is_a_override.rb`

```
GuestA
is_a?(UserA)=true instance_of?(UserA)=false
```

A Guest arrives at `notify` after the check the README treats as
closing the call. The same happens when a refinement redefines
`GuestH#is_a?` (`refine_is_a.rb`).

This is not the admitted omission "a value is known by its class
alone". The check is the thing that was supposed to establish the
class.

## Unacknowledged: a call the table does not name can still enter a promised method

The README says a plain call of a method that is not of the program
does nothing to it. In Ruby that call runs `method_missing`, an alias,
`public_send`, `Method#call`, or `UnboundMethod#bind_call`.

`ruby verification/research/grok-4-7-high-promises/unnamed_entry.rb`

```
method_missing: call=deliver arrived=GuestB
alias: call=deliver arrived=GuestC
public_send: arrived=GuestB
Method#call: arrived=GuestB
bind_call: arrived=GuestB
```

If the translator lists only calls whose text shows `notify`, the leak
list of `notify` can be empty while a Guest still arrives. The README
admits computed `send` and unread code. It does not admit
`method_missing` or alias.

## Unacknowledged: read code can replace a method

The leak kind `defines` is attached to `unread`. Read code can still
replace a method with `define_method`, `class_eval`, or `prepend`.

`ruby verification/research/grok-4-7-high-promises/read_redefinition.rb`

```
define_method: arg=UserD gave=GuestD
class_eval: arrived=GuestQ
prepend: arrived=GuestE
```

After `prepend`, the original body that checks `is_a?(UserE)` never
runs. The model changes `World` only in `unreadChange`.

## Unacknowledged: `Class#new` need not return that class

The README maps `User.new(x)` to the object, then `initialize`, then
the object. An override of `new` can return another class.

`ruby verification/research/grok-4-7-high-promises/overridden_new.rb`

```
GuestG
```

## Borderline: `Binding#local_variable_set`

The README treats a local that `eval` with its binding can write as an
untyped `outer` read. `local_variable_set` writes the same local
without `eval`.

`ruby verification/research/grok-4-7-high-promises/local_variable_set.rb`

```
GuestF
```

If every such write is already meant to fall under "a local can change
out of sight", this is an admitted omission with a missing name. The
README names `eval`, `rescue`, `ensure`, a loop, and a second write.

## Admitted omissions that still break a naive reading

These runs succeed, and the README already leaves the forms out.

- `eval` writes a local (`eval_local.rb`)
- a write in `rescue` (`rescue_local.rb`)
- a block and `yield` (`yield_block.rb`): "There are no blocks."

## Tried, and the Lean theorems stood

- `bin/lean-run --check verification/promises/Promises.lean` succeeded.
- No `sorry` is in `Promises.lean`.
- The shop examples in the file still decide: a circle can close, and
  each `needs_...` place is required of the list.
- `ordered` is a real restriction, and a transitive `above` table meets
  it. It is not an empty hypothesis.

## Not tried

- A Rails boot of Writebook, Campfire, CodeTriage, or Lobsters for
  these promise programs. The breaks are Ruby, not Rails.
- Threads that redefine a method during a call.

# The type of an alias, and the parameters of `initialize`

`alias b a` gives `b` the body of `a`, so a rule may give `b` the type of `a`.
That is right when three things hold:

1. `b` still has the body that the alias gave it. A def, another alias, a
   macro, a hook, a class below, a module ahead of the class, or a refinement
   may give the name another one.
2. The alias copied the def that the rule read. The class above may have given
   the name at that moment: the def stands below the alias, or was taken away
   before it. The alias itself may never have run.
3. The type of `a` stands on nothing but its body. It may stand on who calls
   `a` (what a parameter holds, a variable each caller writes first), on what
   Rails runs before it (`only: :a`), or on its name (`__callee__`).

`cases.rb` holds 40 forms in a plain project and `shop_cases.rb` 17 in a booted
shop, with controls that must keep a type. `values.rb` runs the booted ones.
A case whose type is a union that holds the value, or `untyped`, is right.

`initialize_cases.rb` holds 31 ways for `initialize(item)` to run with a value
that no `Box.new(...)` in the text shows. A class handed to a method of Ruby's
that calls `new` on it, as `[1].to_set(Box)` does, is one that is easy to miss.
`handed_class_shop_cases.rb` holds the same for the libraries of a Rails app.
There no parameter of an `initialize` has a type today, the control included,
so its rows say nothing yet.

A def that reads `id` shows `Integer` on the model's class and `untyped` on the
interface of a record that may not be saved. A case that asks the class alone,
as "a def that only a saved record runs", prints a hole that is none.

`action_name_cases.rb` holds 28 forms, and two controls, for a reader that
takes `:new` in `only: %i[new create]` or `render :new` for the name of an
action. The value of such a key may still reach a send, which counts by itself.
What does not count by itself is a `render` that is a send under another name:
`alias render public_send`, `alias_method`, or `def_delegator`.

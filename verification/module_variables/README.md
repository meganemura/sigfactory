# A module's variable: which writes count, and when it has no nil

Two rules, attacked on 7a8f60f88 with scarp.

- A write counts for a module's variable only where it can land on an object of a class that takes the module (`Receivers.lands?`).
- The variable has no nil where each class that takes the module is a controller that writes it before any read (`WrittenFirst#module_reason`).

`plain_cases.rb` has 32 ways by which a class with a write of its own takes the module, or a write reaches a host, with no `include` in its body: a method object bound to another object, `append_features`, a refinement that imports the module, a hook, a macro, `Class.new`, a copy, and a superclass by another name.
Each is untyped or holds both classes. The right one is `::Integer`.

`written_first_shop_cases.rb` has 26 ways by which the concern's reader runs before the callback that writes, or on an object without it, beside two right ones.
Each keeps `nil` or is untyped. The right ones are `::String`.
Some forms take the rule away for the whole app, as `remove_instance_variable` and `skip_callback` do, so run them with `ONLY=right,<form>` and look at the right one first.

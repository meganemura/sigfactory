# Library files that write a caller's local through a Binding

`BindingUses.writer` reads a loaded library file and names the first place that takes the Binding of someone else's frame and may write a local through it. The two scripts here ask what it leaves out.

```bash
ruby verification/binding_uses/forms.rb [CHECKOUT]
ruby verification/binding_uses/cost.rb CHECKOUT GEMS_FOLDER...
```

`forms.rb` holds 44 library files, each loaded and run in a process of its own with a method of an app that has a local. A row is a `MISS` where the run changed the local and the rule named no place.

`cost.rb` reads the gems of the given folders and prints each file in which a condition that closes one of the families would name a place that the rule does not.

## Families

| Family | Forms | Condition |
|---|---|---|
| The name `binding` is given and not called: `&:binding`, a send, a method object, an alias, a delegation | 1 to 8 and 23 | The name counts as the argument of a call that takes a method's name, as it does in the app's own text |
| A bare `binding` in code that a Proc answers: a subclass, `class_eval`, an included module, a method of Object | 9, 10, 12, 18, 19 | Ask the booted app which defs Proc and its subclasses answer, and count a bare `binding` in one. The name of the enclosing class does not say it |
| The same, with no def the app can be asked about: a refinement, `extend`, a singleton def, `instance_eval` | 11, 13 to 17, 38 | A refinement and a string show in the text. The rest stay unseen |
| A written out string that writes with `class_eval` or `module_eval` | 20, 21 | One reader of such strings for both places: each of the two readers knows calls that the other does not |
| A name that Binding does not answer, but a refinement or `method_missing` does | 29, 31 | Not quiet where the text refines Binding or opens it |
| Traces: `add_trace_func`, a handler with `(...)`, a handler that a subclass defines again | 34 to 36 | The first two are one word each. The last one stays unseen |

On 525 gems (9,153 files under `lib/` and `app/`, the gems that hold a prompt left out) the conditions `cost.rb` holds name no place that the rule does not name today. They find 16 of the 28 forms, and cost no type on those gems.

## Names of classes, or the methods

A rule that takes the names of Proc's ancestors from the booted app and looks for a class of that name in the text answers the second family where the def stands in a class body. `proc_methods.rb` has 12 other ways to give a Proc such a method. The names miss 11: a string to `class_eval`, a class in a variable, `send(:define_method)`, `Module.new`, `Class.new(Proc)`, a class under another name.

```bash
ruby verification/binding_uses/proc_methods.rb [CHECKOUT]
```

The booted app holds the methods as well as the names. Reading each one where its `source_location` says it was written, and counting one that has no file or is not on its line, misses 2 of the 12: a method bound with `bind_call`, and one of the block's own singleton class, which no app can be asked about before the block exists.
In the booted shop a Proc answers 36 methods written in Ruby. None takes a `binding`, and the reading takes 16 ms.

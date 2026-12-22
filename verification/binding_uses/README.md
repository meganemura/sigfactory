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

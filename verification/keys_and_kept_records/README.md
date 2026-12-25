# Keys that no text spells, and records that `||=` keeps

`sifted_shop_cases.rb`: `update!(permitted)` keeps the types of the attributes that no text spells, also where a condition chooses what `permit` takes or a method of the controller leaves pairs out. Each form hands a key that is put together at run time through the chain, one form an app (`ONLY`).

`kept_shop_cases.rb` and `kept_lists_shop_cases.rb`: `story ||= Story.find(id)` keeps the class of the record. The forms write the local in another way, or change what the object holds. Read at b195d6803: no wrong type in 40 forms.

## The keys

| `params` or `permit` is not the request's | 5e83eb0ba | ea05c2a56 | 7acc71562 |
|---|---|---|---|
| a member of a Struct, a reader, a delegate in a class of the app (`kxc` to `kxe`) | **wrong** | see the author's own forms | see below |
| a class made in a controller's def (`kxx`) | not run | **wrong** | untyped |
| a reader made on one controller by `singleton_class.attr_reader` (`kxt`) | not run | **wrong** | untyped |
| a delegate in a concern, a module on one object, `instance_eval`, a Struct or a class in the controller's body, the class side (`kxs`, `kxu` to `kxz`) | not run | untyped | untyped |
| `params=`, `@_params`, a `def params.permit`, `permit` as an alias (`kxg`, `kxk`, `kxl`, `kxr`) | not run | not run | untyped |

The controls `kxa` and `kxb` keep Integer.

### A name that no text spells, at 7acc71562

The sifting method is found by its name in the texts, and the rule asks whether a word of any text spells the name again. A definer whose name is put together at run time spells none. `kxn` puts such a method on one controller with `define_singleton_method`, in place of the `private def` that the rule read, and the key passes: **wrong**, Integer where Ruby gives a String. Main has no type there. `kya` (the same for `params`), `kyb` (`define_method` in the class body), and `kyc` (a concern that prepends a method made of its arguments) are the same question.

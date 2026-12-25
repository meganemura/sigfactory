# Keys that no text spells, and records that `||=` keeps

`sifted_shop_cases.rb`: `update!(permitted)` keeps the types of the attributes that no text spells, also where a condition chooses what `permit` takes or a method of the controller leaves pairs out. Each form hands a key that is put together at run time through the chain, one form an app (`ONLY`).

`kept_shop_cases.rb` and `kept_lists_shop_cases.rb`: `story ||= Story.find(id)` keeps the class of the record. The forms write the local in another way, or change what the object holds. Read at b195d6803: no wrong type in 40 forms.

## The keys

| `params` or `permit` is not the request's | 5e83eb0ba | ea05c2a56 | 7acc71562 |
|---|---|---|---|
| a member of a Struct, a reader, a delegate in a class of the app (`kxc` to `kxe`) | **wrong** | see the author's own forms | see below |
| a class made in a controller's def (`kxx`) | not run | **wrong** | untyped |
| a reader made on one controller by `singleton_class.attr_reader` (`kxt`) | not run | **wrong** | untyped |
| a delegate in a concern, a module on one object, `instance_eval`, a Struct or a class in the controller's body, the class side (`kxs`, `kxu` to `kxz`) | not run | untyped | untyped where run |
| `params=`, `@_params`, a `def params.permit`, `permit` as an alias (`kxg`, `kxk`, `kxl`, `kxr`) | not run | not run | untyped |

The controls `kxa` and `kxb` keep Integer.

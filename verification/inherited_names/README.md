# Modules and superclasses found by another name

A class takes the writes and the methods of what stands in its ancestry. These cases ask what a second name does to that.

- `cases.rb`: 84 programs: 31 ways to find a module through a superclass, 16 ways to put a module above every class, 12 calls inside such a module, and 22 folds that run `attr_writer`, with controls.
- `second_names_cases.rb`: a class, a superclass, or a module opened again under a second name, 18 ways to give the name and 5 things to change.
- `second_names_of_modules_cases.rb`: a module that a class mixes in, opened under a second name, where it writes a variable of the class; and `const_missing`.
- `shop_forms.rb`: the same two kinds in a booted app, for `verification/constant_elements/shop_groups.rb`.

The first three run with `bundle exec bin/probe --checker scarp <file>`.

At fda096c2e two kinds are wrong, 11 of the 20 cases of `second_names_of_modules_cases.rb`; the head fbd13962c gives the same 11:

- `Zk = Zmix`, then `module Zk` with a def that writes `@x`: the class that mixes in `Zmix` keeps the type of its own writes. A class or a superclass opened so is right, and so is a method of the module. The name may come from a plain write, a multiple write, `itself`, or `const_set`, and the scope of the module may have the second name.
- `include Keeps` where `const_missing` gives the module, and a superclass that `const_missing` gives.

In the booted app no form of `shop_forms.rb` is wrong: the control keeps `::Integer | nil`, `const_missing` gives a union, and the second names leave the value untyped. 67a3c61ab, older than the rule for inherited constants, gives the same 11 in a plain project.

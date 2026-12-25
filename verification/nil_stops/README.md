# A parameter whose nil no code sees, and `new` on a constant of no class of the app

`nil_run.rb` runs 36 jobs with nil and asks `NilStops` of CHECKOUT about each. `foreign_run.rb` runs texts where `Lib::Runner.new("a")` builds an object of the app's class, and asks `ForeignClasses`. `shop_forms.rb` holds groups for `verification/constant_elements/shop_groups.rb`.

At fcb1abda6:

- `NilStops` clears no job in which code with a type reads the nil. The two `HOLE` lines for a mixin in a class made below and in a singleton class are held in a booted shop, where the caller's text closes the method. The ones for `error.receiver` and for a string of code give a value with no type.
- It brings a line of `check` on right code: `Job.new.perform(@customer)` behind `return 0 unless ready?`, where `ready?` asks `!@customer.nil?`. The parameter had no type before, and the call no line.
- `ForeignClasses` misses `deprecate_constant "Runner", "::Mine"` of Active Support: `Old::Runner.new(5)` builds a `Mine` through `const_missing`, so the type `String` of its parameter does not hold 5.
- A class that a library stores under a name (`Lib.keep(:Runner, Mine)`) is missed by the class alone and held in the shop, since the text hands `Mine` on.

At e6fd583d9, where the parameters' rules sit on the shared set of typing rules:

- Both points above are closed. The class of `deprecate_constant` holds its parameter untyped, and the guarded call on right code brings no line.
- `random_forms` with three seeds (5521, 88, 907), 4,000 jobs each: 2,813 cleared, none reads a nil.
- `test_forms.rb`: a test that passes nil and replaces the next method by a stub, by `define_singleton_method`, by a def on the object, or by a mock leaves the parameter untyped.
- `lent_forms.rb`: `LentNils` leaves out a real finding. `Zold#zput` has a signature by hand that takes a `::Customer`, and its body reads nil. Where the app also has a `Zjob#zput` whose parameter is typed `::Customer` without the test's nil, a test's `Zold.new.zput(@customer)` gets no line, though the base prints one. The two are compared by the name of the method and the type alone, never by the class that the call reaches. A library's `Pathname.new` beside an `initialize` of the app keeps its line, since the types differ.
- `callback_names.rb`: Active Support raises SyntaxError for a callback whose name ends in `?` or `!`, so a name that ends so is none of its.

At 599f1301c the form of `lent_forms.rb` gets its line back. At df24365b1, where an old scarp names no method for a refused call, seven forms were run with scarp 0.4.0: the line on right code is gone, and the line stays wherever a signature by hand refuses the value.

# A copy that is no copy of a class

`instance_variable_set` with a name made from the class's own name writes a known variable, as long as no copy of the class gets another name.
`kind.dup` in a private method counts as no copy of a class where every call of the method hands it an association's value (`lib/sigfactory/value_copies.rb`).

The calls of the private method are read well: 19 forms of a second def, `super`, a send, a method object, an alias, and a second write of the parameter all kept the copy open.
The value is not. The rule takes a bare `coupon` for an association when any model of the app has one of that name and no text defines a method `coupon`.
It does not ask whether the class around the call is that model.

`shop_cases.rb` has the right form and six wrong ones, and `run_forms.rb` shows what Ruby gives.
On e19b696ad the variable was typed `::String` and held 1 where `coupon` is

- a member of a Struct or a Data,
- answered by `method_missing`, by `delegate_missing_to`, or by OpenStruct.

A `let(:coupon)`, a local that a render hands a partial, and a method of a library's class above have the same cause. The rule releases them too, asked alone; they did not run in a shop.

A right rule counts a call only in a class that the booted app shows to hold the association: the model itself, or a concern whose every host does.

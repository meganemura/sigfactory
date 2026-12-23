- `class_attribute`, `mattr_accessor` and `cattr_accessor` with their halves and thread forms, `attr_internal`, and `attr_accessor`, `delegate` or `alias_method` on `singleton_class` now give their methods to the class in code that sigfactory reads as text, such as a gem or an app's tests.
  An alias of a method that the text does not show is declared too, and takes anything.
  The methods are untyped, and calls of them are no longer refused.
- An instance variable that the writer of a `class_attribute` or an `attr_internal` may write no longer takes its type from the other writes alone.
- With `Sigfactory.infer_types = true`, a method of a model that a macro of the app's own makes, with `define_method` or a string given to `class_eval`, gets its type from the code the macro writes, where the text shows every call of the macro.
- In a gem, `sigfactory check` checks a module's methods on the classes that include or extend the module, however many there are.
  A def that ends its line with `# :nodoc:` is checked so too, there and in an app.
- In a gem, a class that includes an `ActiveSupport::Concern` has the methods of the concern's `ClassMethods` or `class_methods` block, and what the concern's `included` block mixes in or makes with `class_attribute` and the like.
- `sigfactory rbs` takes less time on a large project, most of all with `Sigfactory.infer_types = true`.

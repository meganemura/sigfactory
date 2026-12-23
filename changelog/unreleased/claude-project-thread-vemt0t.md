- `class_attribute`, `mattr_accessor` and `cattr_accessor` with their halves and thread forms, `attr_internal`, and `attr_accessor`, `delegate` or `alias_method` on `singleton_class` now give their methods to the class in code that sigfactory reads as text, such as a gem or an app's tests.
  An alias of a method that the text does not show is declared too, and takes anything.
  The methods are untyped, and calls of them are no longer refused.
- An instance variable that the writer of a `class_attribute` or an `attr_internal` may write no longer takes its type from the other writes alone.

# A module that a text mixes in while the program runs

The rule: a module keeps the types of its variables where the module that includes it is mixed in by a call that runs later, since no signature is written from such a call.

`plain_cases.rb` holds 31 forms for `bin/probe`. `Stamped` includes `Signed`, whose `@seal` is an Integer, and some class gets `Stamped` later. The type must take in every write that lands on an object of that class. What it missed:

- The class is a library's or Ruby's, or stands below one, and writes the variable itself: `@address` of `Net::HTTP`, `@progname` of `Logger`, `@hash` of `Set`, `@delegate_sd_obj` of a delegator, `@args` of an error of `optparse`. No text of the project shows the write.
- The class writes with `rescue => @seal` or with `for @seal in`.
- `attr_writer` gets the name from a list in a block.

Conditions for the rule:

1. The class that gets the module is one of the project's own, and so are the classes and modules above it, but for Object. Any other class, or one that the call does not name, leaves the variable untyped, unless what the libraries write is read.
2. Each way to write a variable counts, whatever node Ruby's parser gives it: a target of `rescue`, `for`, and a multiple assignment is a write.
3. A writer that is made from a computed name opens every variable of the class.

`singleton_new_module.rb` (for bin/probe): a module with no name that goes on a class itself. On main (fda096c2e) `singleton_class.include(Module.new { def size = "late" })` is not seen, and a call that reached the class above keeps its type. With `prepend`, `extend`, `class << self`, or a named module it is.

`new_module_cases.rb` has 60 more ways to make, fill, or mix in a module with no name. At c20df8de9 all of them leave the result untyped.

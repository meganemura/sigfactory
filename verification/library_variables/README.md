# Writes of a variable that a library's reader reads

`errors`, `request`, `Time.zone`, and `Rails.application` get their types while no code of the app writes the variable they read. A write counts unless the text shows that it lands on another object.

`writers.rb` asks a booted shop which classes and modules stand above an object that one of 12 readers reads, and opens each of them in a text that writes the variables: 309 pairs. Then it writes the variables in 39 other ways on eight of them (`class_eval` by a list or a local, a concern, another name for the class, `rescue => @errors`, `attr_writer`, a refinement).

```bash
SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby verification/library_variables/writers.rb APP
```

It takes about four minutes. The condition it holds the rule to:

> A write in a class or module lands on each object that has it among its ancestors. `Object` and `BasicObject` are above every object, `Module` and `Class` above each class's own object. Where the texts do not show a class's line, as with a library's class that is opened with no superclass, it may be above any.

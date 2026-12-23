# Which objects can a write of an instance variable land on?

An instance variable has a type only where every write of it is known. Some writes do not say which object they write on, and until now one of them held back every variable of an application.
This page gives the rule that says where such a write can land.

## The writes that hold variables back

Three forms do most of it in the four target applications:

```ruby
records.each { |record| @last = record }              # with which self does the block run?

module Memoized
  def memoize(name, value) = instance_variable_set("@#{name}", value)   # which class, and which variable?
end

included_block = proc { class Entry; @size = 1; end } # a class statement in a block
```

The old rule counted the first for `@last` on every class, the second for every variable of every class, and the third for `@size` on every class.

## The rule

Let `W` be a write and `C@x` a variable. `W` counts against `C@x` when it can run with a self that is an object of `C`.

1. **A block that keeps its self.** A block with a write runs with the self around it when every method the call can reach only yields to it. The checker says which methods the call reaches, and it counts only where the call is typed. Such a method is one of these:
   - A method of Ruby's own from a list (`BlockSelf::CORE`), where neither a gem, as the booted application shows, nor a text of the application gives the class another method of that name or prepends a module to it. The list leaves out each method that changes self or gives the block back as an object, such as `instance_exec`, `define_method`, `Class.new`, `proc`, and `Hash.new`.
   - A method of the application whose def yields and does nothing else with the block: no block parameter, no `...`, no `super`, no `binding`, and no send or method object. It is the one definition of its name in all texts.

   Two calls of one name on one line are left out, since the checker's line does not tell them apart.
2. **A class statement in a block** has a self of its own, whatever runs the block. The checker reads its writes on that class.
3. **A call of `instance_variable_set` on self**, in a def that stands in a class or module statement, writes on an object of that class, or of what mixes the module in. The variable's name need not be known. It counts against `C@x` where one object can be both (`Workspace.lands?`):
   - Two classes share an object when one inherits from the other. An unknown link between them counts as yes. The booted application gives the superclasses of a library's class (`lineages` in the facts).
   - A module's objects are those of its hosts. The booted application gives the hosts, and a module with none counts for every class, and so does one that code mixes in while it runs, or by a name the text does not give.
   - A view object takes the writes of its helpers and of the classes above `ActionView::Base`.

Every other write counts as before, against each variable of its name, or against all of them where the name is not known.
A class statement opens the class of its written name only where the booted application holds the def there, or where no text gives a class a second name.

## A link that the text does not settle

"One class never shares an object with another" holds only where each superclass and each mixin is the one that Ruby makes. `Placed` reads the links and takes one that is not shown for a link to anything:

- A module that is mixed in while the code runs, or in a class statement that may not run, brings the modules it includes with it. All of them count for every class.
- A written name is looked up as Ruby does: through the nesting, then through the ancestors. Where that finds more than one constant, or a text gives the name a value, the link is not settled.
- A class whose superclass is a call, a variable, or a name not settled may be below any class.
- A def on one object (`def crate.poke`, `class << crate`), a def at the top of a file, and a block that a template hands to `instance_exec` write on an object the text does not show, so it counts for every class.
- A class statement in a block or a condition opens a class of its own only where no other class has that name.

A write with no settled place adds its type to each variable it may land on, which holds wherever it lands. Where the checker gives it no type of plain classes, or does not read it, those variables stay `untyped`.

## A variable of the class itself


`def self.root = @root ||= build` writes a variable of the class, not of its objects, and RBS has a form for it: `self.@root: Root?`. Each subclass has one of its own, written by the same defs, so one type with `nil` holds for all of them.
It is written only where all of these hold (`ClassState`):

- Every write of the name, in every text, stands in a `def self.` in the body of a class or module, or in a def of its `class << self`, and all of them on one owner. A def in a block, in another def, or on a class named by a constant or a local does not count.
- The checker reports the same writes.
- No superclass, and no module that the class includes or extends, comes from outside the texts, but for `Comparable`, `Enumerable`, and `Kernel`. A library's methods run on the class too, and Active Record keeps its own `@content_columns` there.
- The type names no elements of a collection. A list that a class keeps can grow after the write, and nothing follows it.
- No symbol or string of a text spells the name, with or without the `@`, so no macro makes a writer of it, and no `instance_variable_set` takes a name that the text does not give. Neither does a macro, such as `attr_accessor *NAMES`, but for one in a class whose superclasses are all known and are none of `Module`'s: its writers run on that class's instances alone.

A class is an object too: it runs the methods of `Module`, `Object`, and the modules it extends. So a variable of such an owner loses its type where a class or a module writes one of the name itself. This closes five wrong types that stood before.

## An attribute writer of a module

`attr_writer :x` in a module writes `@x` on whatever the module is mixed into. It counts for a class only where the module can be mixed into something of the class's family. Where a text may mix the module in unseen, by `extend`, `send`, a computed name, a method taken out of the module, or a constant that gives the module a second name, the variable stays `untyped`. This closes nine wrong types that stood before.

## What it takes for granted

- A method of Ruby's own on the list yields to the block and changes no self. A test runs each one (`test/block_self_test.rb`).
- A library that the application loads writes no variable on the application's classes under a name that the application uses there, but for names that begin with `@_` and `@parent_name`.
- A library gives back no list or hash of a subclass that both overrides an iterator and runs the block on another object, under a type that says `Array` or `Hash`.

## Counterexamples tried

`test/probes/class-state/` holds 150 cases on a class's own variables, `test/probes/write-places/` 213 on links and places that a text does not settle, `test/probes/module-writers/` 68 on the writers of modules, and `test/probes/write-reach/` 75: a block handed on to `instance_exec` by each way we found, iterators that a class, a module, a refinement, or an object replaces, modules mixed in late or by a computed name, methods bound to another object, and classes under a second name. No written type fails to hold the run-time value, with Steep and with scarp.

## What it types

Four applications, with inference and interfaces on, checked with scarp. The counts are the instance variables outside the generated view classes that have a type.

| Application | Before | After | All |
|---|---:|---:|---:|
| Lobsters, without the one file that reads YAML | 49 | 73 | 231 |
| Campfire | 25 | 30 | 156 |
| CodeTriage | 28 | 28 | 120 |
| Writebook | 0 | 0 | 67 |

No variable loses a type, and `sigfactory check` reports the same lines.
Lobsters as it is stays at 0: `YAML.load_stream` in a Rake task may build any object ([the open question](../../open-questions/objects-read-back-from-data.md)).
Writebook stays at 0 because a `class_eval` of a filled-in string may write any variable.

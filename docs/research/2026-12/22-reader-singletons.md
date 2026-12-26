# Five ways past the premises of `Time.zone`, `request`, and `headers`

A shipped type of a library's reader holds while only the library writes what the reader reads, and while the library's own method answers the call.
A review after the merge found three places where the app takes one of these away and the type stayed, a search for ways past the next types found a fourth, and a second review found the fifth.

**A class that passes the call on.**
`Current.request = request` writes no controller, so a call of a writer on one of the app's classes did not count.
A class with a `method_missing` can pass `Relay.request = 7` to a controller, and `request` stayed `::ActionDispatch::Request` where it held 7.
The check now asks the booted app: such a call is left out only where the class, or a superclass of it, has a method of that name on itself, as `CurrentAttributes` makes one for `attribute :request`.

**A file the check does not read.**
A Rake task with `Time.zone_default = nil` runs in the app's process, and no checked file holds that call.
Writes and calls of writers are now looked for in every file of the app that holds code: Rake tasks, initializers, scripts, tests, and templates, the last through the Ruby their handler makes of them.
A template writes on its view, so such a write counts only for a variable whose reader the view itself answers: Lobsters names a variable of a view at run time in one template, and counting that as a write of every variable took 369 types away.
In a test file, a call with no receiver in an example runs on the example, so `process(mail)` in a spec of a mailbox calls no writer. In a block that runs on another object, such as one given to `instance_eval`, it counts.
The types kept from the last run are decided again when one of these files changes.

**A method of one object.**
`def Time.zone = 7`, `response.define_singleton_method(:headers) { 7 }`, and `class << zone` answer ahead of the library's method, and no variable is written.
One check now covers every library method with a shipped type.
A definition takes the type away where its text gives the method's name and it is made on one object, or on the class by code that runs after the boot.
A `define_singleton_method` with a computed name counted for every name; [it counts now for a name that its text spells](22-names-in-sight.md).
It does not count where the booted app shows that its owner is no class whose objects have the method.

**A module mixed in after the boot.**
A method with `Time.singleton_class.prepend(OddZone)` puts the `zone` of `OddZone` ahead of the library's once it is called, and the text of `OddZone` names no owner that has the method.
A definition in a module now counts for every object where code that runs after the boot hands that module to `include`, `extend`, `prepend`, or one of their kin, by name or through `send`, and so does a definition in a module that one holds.
Where the mixer is handed something else than such a name, it may be any module of the app: a constant in parentheses, a splat, a local, a parameter, the two sides of a condition, `Other = OddZone`, or `OddZone = Module.new`.
There every definition of the method's name counts, unless the app shows that it stands in a class.
A string is no module, and `include` with no receiver in a spec is RSpec's matcher, so neither counts.
A class body or an initializer that mixes a module in while the app boots is not counted here, since the booted app shows what it did.

**A mixer that the boot did not run.**
`lib/odd_change.rb` with `Time.singleton_class.prepend(OddZone)` at its top level runs when a method requires the file, and the booted app shows nothing of it.
So every mixer counts in a file that the facts' inputs do not name as loaded: a Rake task, a file of `lib/` outside the autoloaded directories, a template, and a file of `config/environments`, of which a boot loads one.
A mixer in a branch counts too, since another process may take it: `Time.singleton_class.prepend(OddZone) if ENV["ODD"]` in an initializer.
A class statement in such a file makes a class of its own unless the booted app holds one of that name, and what the body of a new class mixes in is not counted, as in a test class with `include Helpers`.
Lobsters, Campfire, and Writebook lose no type by this.

**A statement that the boot skipped.**
An initializer that the boot loaded may still hold code that did not run: `while Thread.current[:odd_zone]` around the `prepend`, or `return unless Thread.current[:odd_zone]` before it.
The booted app shows no mixin, and `load` runs the file again later, or the next process does, with another answer.
A list of the nodes that may skip code would need every form of Ruby, so the rule lists the other side: the nodes that always run all they hold, such as a class body, a list, a plain assignment, and the arguments of a call.
Code in any other node counts as run after the boot, and so does what follows a statement with a `return`, a `next`, a `raise`, or a `throw` in it.
A block counts as run only where the call always runs it once: `class_eval` and its kin, `tap`, `Module.new`, `to_prepare`, and `ActiveSupport.on_load` of a hook that the booted app says it ran.
A `def` follows the same rule as a mixin: one that the boot may have skipped, or one in a file that it did not load, may answer ahead of a library's method on a class that inherits the method, or in a module that such a class mixes in.
A method that a typed one calls by name is asked for in the same way in the files that the check leaves out.
Lobsters, Campfire, and Writebook lose no type by this.

**A write on another object.**
`controller.instance_eval("@_request = nil")` writes the variable in a string, and `HeadsController.define_method(:go) { @_request = nil }` in a block that runs on another object than the class around it.
A string that parses as Ruby now counts for what its code writes, and a block counts as run on an unknown object unless a core iterator of a literal, such as `[1].each`, takes it.

## What runs only the second time

A file that the boot ran can be loaded again, and then run what it skipped the first time.
The first rule for this looked at statements: a mixer in a loop, after a `return`, or in a block that may not run.
A review found more forms, and each one is an answer to the same two questions.

1. *Did the boot run this?* `[(return unless flag), Time.singleton_class.prepend(OddZone)]` leaves in the middle of a list, so every part of an expression that comes after one that may leave counts, not only the next statement.
   `gate.tap { ... }` runs no block where `gate` has a `tap` of its own. A block counts as run only where Ruby's or Rails' own method runs it for certain: a body of a constant or of self, `Module.new`, or what Rails runs at each boot, and only while no text defines a method of that name.
2. *Does the mixer get the same module again?* `Pick = flag ? OddZone : Module.new` gives another one the second time. What a mixer gets is one module where it is self, a constant, a module made on the spot or by a method of the app that only makes one (`FullTextSearch[:title]`), or a chain of a library's calls such as `Rails.application.routes.url_helpers`. A constant is one where every text that writes it gives it such a value.

A module of the booted app whose body skips a definition (`define_method(:zone) { 7 } if flag`) counts for every class, because the facts do not say which objects hold a module on their own side.

## A mixer under another name

`alias attach extend` in a class body, and then `GiftCoupon.attach(LocalCount)` in a method, changes `count` as `extend` does, and no text calls `extend`.
Every reader of what the app may replace looks for Ruby's own names, and there are many of them, so a list of aliases in each would be out of date at once.
The names are put back in one place instead: before any of them reads the app's texts, a call by a name that the app gives to such a method is written with Ruby's name, on the same line (`Renamed`).
It follows `alias`, `alias_method`, `define_method` with a method object, `def_delegator`, and `delegate` with a prefix, an alias of an alias, and code in a string, for the mixers, the sends, the definers, and the calls that run a block or a string on a class.
Where the text does not spell the new name, gives one that means something else already (`alias send extend`), or keeps a mixer as an object (`SWAP = Time.singleton_class.method(:prepend)`), any module may be mixed into anything.
A literal that hides one of Ruby's names, by an escape (`:"ex\x74end"`) or in parts (`"ex" "tend"`), is written out first, since each reader looks for the word before it parses a text.

A call by such a name counts on every receiver, though only one class may have the name.
None of the four measured apps and not the fixture gives one of these methods another name, so no type is lost there.

## What it does not see

A definition by any other call with a computed name still goes unseen, as does a module of a gem that `extend` gives one object, since only the app's own files are read.
Campfire sends a computed name to an object the text does not name (`relation.public_send(direction, size)`), so counting these would take every one of these types away there.
The methods that a contract marks `closed: true` counted them until [a computed name counted only where its text spells the library's](22-names-in-sight.md).
An object that YAML or Marshal builds can hold any value in any variable, and no write shows it.
A writer called by a name that a method object or a list gives, such as `public_send(names.last, request: nil)`, goes unseen too.

## Measured

On Lobsters, Campfire, and Writebook, with types from bodies on, no typed call is lost: 2,630, 726, and 581 of the calls the app writes have a typed receiver before and after.
Of the seven cases of the first review, the six holes are untyped now, and the control, `Current.request = 7` on a class with a `request=` of its own, keeps its type.

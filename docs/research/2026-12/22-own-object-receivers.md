# Does "the module is never a value" follow from its mentions?

A candidate keeps the types of `Rails.application`, `Time.zone`, and `Time.current` where the app's texts may run a method by a name they do not spell, on this sentence:

> `Rails.application=` can only be called on `Rails` itself, and in every file of the app each mention of `Rails` is the receiver of a call from a fixed list that hands the module to no one, so no call of the app can have it as its receiver, whatever hides the method's name.

The same is said of `Time` and `zone_default=`.
This entry judges the sentence before the candidate is handed over. The candidate is a module `HeldObject`, a patch on cfae9505, read by someone who did not write it.

The result: the sentence does not hold as worded. Twelve forms keep the types in the candidate and run the writer in Ruby 3.4.10, each with every mention of the module on the list.
It holds with one more condition, which the booted app can check, and with two premises said aloud.

## What the sentence needs

A call of the writer needs the module as its receiver, and that step is right.
The step that fails is "the app has the module only through its constant, or by a lookup on this list".
App code can have the module in three more ways.

### As `self`

A method that the app defines on something the module is an instance of runs with the module as `self`, with no mention of it, when Ruby or a library calls that name on the module.
For `Rails` that is `Module`, `Object`, `Kernel`, and `BasicObject`. For a class such as `Time` it is also `Class` and the singleton classes of its superclasses.
A mention the candidate allows is enough to make the call: the path `Rails::Reset` calls `const_missing` on `Rails` when the name is missing.

For a class there is a second road. A method on an ancestor of its objects (`Object`, `Kernel`, `Comparable`, a method at the top of a file) runs with an object as `self`, and `self.class` is then the class. The candidate does not count `self.class` as a lookup, on the ground that the class of self is one the app's code opens. That holds in a class the app creates and not in one it reopens.

| Form | Writer ran |
| --- | --- |
| `class Object; def set_on_class(name, value) = self.class.public_send("#{name}=", value); end`, then `Time.now.set_on_class("zone_" + "default", nil)` | `Time.zone` is nil |
| the same def at the top of a file, called with `Time.now.send(:set_on_class, ...)` | `Time.zone` is nil |
| `class Module; def const_missing(name) = name == :Reset ? public_send("applica" + "tion=", nil) : super; end`, then `Rails::Reset` | `Rails.application` is nil |

**A condition closes it, and the booted app can supply it.** Ask the booted app for the ancestors of the module's singleton class and, for a class, of the class. A def, a mixin, or a reopening in the texts that lands on one of them, a def at the top of a file included, makes `self` a possible holder there: `self.class` is then a lookup, and a method run by a name not spelled on `self` counts as run on the module.

### By a lookup that is not on the list

The candidate lists the calls that find a module with no mention. The list is a list of forms, and three more were found at once.

| Form | Writer ran |
| --- | --- |
| `Time.now.then(&:class)`, `Time.now.public_send(:class)`, `[Time.now].map(&:class).first`, `Time.now.try(:class)`, each followed by `.public_send("zone_" + "default=", nil)` | `Time.zone` is nil |
| `Marshal.load("\x04\bc\tTime")`, and the same for a module | `Time.zone` is nil, `Rails.application` is nil |
| `YAML.unsafe_load("--- !ruby/class 'Time'\n")` | `Time.zone` is nil |

The first row is one cause: the symbol `:class` is left out of the names that count, since `class:` is everywhere as a label. It can count where a method name is taken, as the argument of a send and as `&:class`, and stay free as a key.
The other rows are deserializers, and `Marshal.load` of a file spells nothing at all.

More forms will not close this: which calls can return a module is a question about every method of Ruby and of every library.
A sweep of the CRuby 3.4.5 source and of Active Support, Active Record, Active Job, GlobalID, and Zeitwerk for ways to come to hold an existing module without writing its constant found 144, each run on Ruby 3.4.10 ([the table](../../../verification/own_object_receivers/lookups.md), `lookups.rb`). The candidate's list has 23 of them. Among the others: an alias constant or a table that a library keeps, `alias_method :kind, :class`, the receiver of a rescued error, a class given back by a deserializer or a cache, and 40 hooks in which Ruby or a library passes the module to the app's code as `self` or as an argument. The count is what was found, not what exists.
So the honest wording is a premise, with the list as its check for the common forms: *the app's code gets a module from no call but the ones listed.*

### In a string that a library runs

`def_delegator "Rails.itself", :public_send, :on_rails` and `delegate :public_send, to: "Rails.itself", prefix: :rails` (Active Support 8.1.4.1) both run `Rails.application=` through the method they make. The string is not the module's name as a whole, and no call the candidate knows runs it.
The candidate's code states this as a premise, that the app writes the module's constant in no string but one a known call runs. The note of its conditions does not, and it should.
It can also be checked in part: a string of a Ruby text that holds the module's name followed by `.` or `::` is code about the module.

## The premises, as the proof uses them

- **G1.** No library hands the app's code the module: as a block's parameter, a return value, the `self` of a block, or, added here, an argument of a method of the app that Ruby or the library calls, such as `included(base)`.
- **G2.** The app's code gets a module from no call but the ones the rule lists.
- **G3.** The app writes the module's name in no string that something other than a listed call runs.

All three have one falsifier, and it is complete for the runs observed: the claim is about two methods. A run-time review can prepend a module to the singleton class of `Rails` and of `Time` that reports each call of the writer after the boot with its caller. A call from the app's code that the rule did not find by its spelled name refutes the rule, whichever premise it broke.

## Replay

Ruby 3.4.10, from a checkout that has the candidate, with `PATH` standing for `verification/own_object_receivers`:

```sh
bundle exec ruby -Ilib PATH/rule_forms.rb   # KEPT: the candidate keeps the types
ruby PATH/ruby_forms.rb                     # needs activesupport; what the readers give after each form
```

`rule_forms.rb` has three controls: nothing hidden, a computed send on a record, and `Time.now.class` followed by a computed send, which the candidate withholds as it should.
`Rails` in `ruby_forms.rb` is a stand-in module with the same public writer, since the forms use nothing else of it.

## Decision and next test

The types should not stand on the sentence as worded. Add the condition on `self`, count `:class` where a method name is taken, add the deserializers to the lookups, and state G2 and G3 beside G1.
After that the twelve forms should read `none`, and the count of calls that keep a type on the four applications says what the condition costs.

The same shape came up for constants written with a literal ([the entry on its conditions](22-literal-constants-conditions.md)): an effect that needs a name or a receiver happens only where a text shows it, unless a string runs as code, a name is not spelled, or a library acts on its own. One statement of that, proved once over a trace of a run, would serve both rules and the premise that every type from a def body already takes.

## Under the premise on a library's values

The project has since taken one premise for the values a library holds: no code replaces such a value under a hidden name, which is a name the code computes, a string that is run, or a lookup that does not write the constant.
Every form of this entry computes the writer's name, so each is outside the premise and is no longer a counterexample. G2 and G3 are that premise, and G1 stays a condition that a rule shows or states.

`verification/lean/LibraryValues.lean` states the premise once as a hypothesis, `NoHiddenReplacement`. It holds a proof that the object is a library's, so no statement about a class or a constant of the app can assume it.
Two theorems say what a rule still has to show:

- `unreached`: the object closed and quiet over the bodies as they stand in plain sight, without their lookups and without the names they compute.
- `unreached_by_name`: or the key alone. Where no text gives the writer's name in plain sight, on the value or in any send, nothing replaces the value, and the rule asks nothing of who has the object.

The second needs no list of the calls that hand a module on, and it leans on the premise less: a writer's name spelled after a lookup, as in `Time.now.class.zone_default = nil`, is hidden by the letter of the premise and still takes the type away.
The file also holds a program where the premise is false, so it is an assumption to record with each type that rests on it, never a result.

```sh
bin/lean-run --check verification/lean/LibraryValues.lean
```

## A computed send that passes nothing

One hidden name needs no premise. A send that passes nothing runs no method that needs an argument, whatever name it computes: Ruby raises ArgumentError before the body starts.
`LibraryValues.unrun` states it: where every site either passes nothing or gives a name in plain sight that is not the writer's, no site runs the writer, with no hypothesis.

It asks two things of a rule. Every writer of the value needs an argument, which `Method#parameters` answers in the booted app; a writer that takes nothing, such as a reset, is run by such a send, and the file holds that as an example. And "passes nothing" is read from the text: no positional argument, no splat, no keyword, no keyword splat. A block is not an argument.
In Ruby 3.4.10, on a setter reached by a computed name: `send(n)`, `send(n) { }`, `send(n, *[])` and `send(n, **{})` raise and leave the value; `send(n, **{a: 1})` and `send(n, *[1])` write it. So a splat counts as passing, since the text does not show it empty.

A method that such a send does run may itself call the writer. That call is a site of its own, in plain sight where the method is the app's, and under the premise where it is a gem's.

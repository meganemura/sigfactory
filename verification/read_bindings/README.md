# A Binding that is only read

A rule on paper, with what it would open. Nothing in `lib/` does this.

`FrameWrites` leaves every local of a project unread once any text names a way to a Binding, wherever that stands.
A tracer that writes `binding = event.binding` and then only `binding.local_variable_get(name)` therefore takes the types of the whole project, and with them the [interfaces of its parameters](../interface_parameters/README.md).

## The rule

A call of `binding` with no argument, on any receiver, is a read when its value reaches nothing but these places:

1. **The receiver of a call that reads.** `local_variable_get`, `local_variable_defined?`, `local_variables`, `receiver`, `source_location`. The name that is read may be computed, since the call writes nothing.
2. **A test.** The condition of an `if`, `unless`, `?:`, `&&`, `||`, `!`, or `&.`, or the receiver of `nil?`.
3. **A local of the same def,** written once, whose every read is again in one of these places. A read in a block counts as a read of the def.
4. **A parameter** of a method of the project that the call surely reaches, that has one body, and whose every read of the parameter is again in one of these places. The parameter is not written over.

Any other place is an escape, and the project is held back as it is today.

## What in the same text could still write a local

Each of these has to end the reading.

- `eval`, `instance_eval`, and `irb` on the Binding. A string in `eval` may assign, also one that looks like a question, as `b.eval("n = 2; method(__method__)")` does. `irb` runs what a person types, and `FrameWrites::READS` lists it as harmless today.
- `local_variable_set` on it, or `send`, `public_send`, `__send__`, `try`, and `method` on it with any name.
- `tap`, `then`, `itself`, `dup`, and `clone`, which hand the same frame on under another name.
- The value as the last statement of a def or a block, in `return`, `yield`, an instance variable, a constant, an array, a hash, or an argument that rule 4 does not follow.
- A local that a second write, a multiple assignment, or a block parameter of the same name gives another value.
- `binding.local_variable_get(:held)` where `held` is a Binding itself: what is read out may be one. The write through it names `local_variable_set` or `eval`, or is a computed send, and each of those is still looked for in every text.
- A project that defines, aliases, or refines one of the reading methods on `Binding`. The constant `Binding` in a text holds the project back today, and has to go on doing so.

The rule removes one reason. The other names (`local_variable_set`, `set_trace_func`, a symbol or a string that spells one of them, and the pair of computed sends) stay as they are.

## What it would open

Ten gems, interfaces on, at b5120efb: three get interfaces (53 parameters) and seven get none.
The lines that hold the seven back were taken out by hand in a copy, form after form, until none was left.

| gem | parameters | the rule alone | every form taken out | the other forms |
| --- | ---: | ---: | ---: | --- |
| bulldogger | 243 | 0 | 48 | a string given by a person, run with `eval` on a Binding; a method object for a computed name |
| sigtap | 240 | 0 | 33 | method objects that are only asked where they stand; `public_send` of a name from a literal list |
| sigmold | 194 | 0 | 32 | `public_send` of any name, and `class_eval` of a string, which are what the gem is for |
| quint_driver | 332 | 0 | 57 | a method object that is only asked where it stands; `public_send` of an operator; its own methods named `eval` and `try` |
| rubocop-dynamic_methods | 179 | 0 | 25 | names in lists that are only compared, and names passed to a library's `method?` |
| tidemark | 65 | 0 | 16 | the result of a template whose text is a file of another application |
| archspec_diagram | 55 | 0 | 9 | `instance_eval` of a file that a person gives |
| total | 1,308 | **0** | 220 | |

The last count is a ceiling: it stands on copies whose code was changed.
Three of the seven (bulldogger, sigmold, archspec_diagram) run code that comes from outside, and tidemark runs a template from outside, so no reading of their text can open them: 105 of the 220.
The rest, 115 parameters in three gems, needs between three and five rules each.

So the rule is right to write down and not worth building for these gems. It would be worth it in a project where a read-only Binding is the one reason.

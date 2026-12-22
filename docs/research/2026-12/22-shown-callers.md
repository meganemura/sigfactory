# When are the calls a text shows all the calls?

Several rules take it as given that the checked texts show every caller of a method, every definition of a name, or every write of a constant.
The Lean files that use such a list take its completeness as a hypothesis: `CallerRoots` and `CallerUnion` are given every caller, and `Lifetime.frame` is given `Covered`, that each event of the run is at a listed site.
`ClosedWorld` says of its own answer that no proof stands behind it yet.

[`ShownCallers.lean`](../../../verification/lean/ShownCallers.lean) proves that completeness for one shape, from four conditions on the texts and one premise about libraries.
It is a model, checked with Lean 4.36.0, and no rule reads it yet. No default and no coverage number changes.

## The shape

A method uses its parameter as a name: `public_send(direction, size)`, or `class_eval "def #{name}"` in a class macro.
The texts show calls of the method with a literal at that parameter.
The claim wanted: each time the body runs, the parameter holds one of those literals.

The circle in it is that a method that runs another by a name it is given can run any method, also the one whose callers are being counted, and whether it does depends on its own callers.

## The model

A site of the texts has a host (the method whose body holds it, or none at the top of a file), a name (the method it runs), and an argument (what it gives at the parameter). Name and argument are each a literal, the host's own parameter handed on, or computed.
`Runs lib sites m v` says that in some run the body of `m` runs with `v`: a library calls a method of `lib` with any value, and every other call is at a site, at the top or in a body that runs.

A set of methods is accepted together when:

- **quiet**: no library and no part of Ruby calls one of them on its own;
- **named**: no site takes a computed name;
- **spelled**: each call of an accepted method by its name gives a literal;
- **handed**: a parameter is used as a name only in an accepted method, and no literal that method is given names an accepted method.

`shown` proves: each run of an accepted method has, at its parameter, a literal that the texts show at a call of that method by its name. It depends on `propext` alone.
The proof is an induction over the run, so no order among the accepted methods is asked for: two methods that each run what they are given are accepted in one step.

`written` reads the same theorem for a method with no body of its own, such as `const_set` or `define_method`: where it is accepted, it never runs with a name that the texts do not spell at a call of it. That is the statement "every write of a constant, and every definition by name, is in the texts", for the writers that take a name.

Each condition has an example in the file that breaks it and runs the method with a value no text spells.

## What stays outside

- **quiet is a premise.** A reader of the texts can check most of it: the name is no operator, hook, or setter, no text hands it on as a symbol or a string, no file of a booted library spells it, and it is not one of the names CRuby calls on its own. A sweep of the CRuby 3.4.5 source for those names found 764. What is left is that a library calls a method of the app only by a name its files or the app's texts spell.
- **The reader.** That the sites are all the calls of the app's code, and that `computed` is answered wherever a parameter is assigned again, is optional, or a string runs as code, is the reader's duty. No Ruby reader produces these sites yet.
- **Receivers.** A writer that needs a certain object as its receiver, as `Rails.application=` does, needs a statement about who holds the object. This file is about names.

## The lists it would replace

On cfae9505 the rules ask "does this call run a method by a name?" and its kin with lists of their own, and the lists differ. `ClosedWorld` says where two lists disagree, one of them has a hole. The table is from a mechanical read of the constants, and the first two rows were read by hand. No difference was run as a counterexample.

| Question | The lists |
| --- | --- |
| Is this call a mixin? | six names in `closed_world.rb:133` and `redefined.rb:1547` (`include prepend extend extend_object append_features prepend_features`); three in `assigned.rb:608`, `given_names.rb:34`, `outline.rb:1236` |
| Does this call run a method by a name? | three sends in `closed_world.rb:29`; `try` and `try!` added in `outline.rb:355`, `parameters.rb:119`, `reflect.rb:1349`; `send_action` in `assigned.rb:408`; `singleton_method` among the method objects of `closed_world.rb:33` and not in `outline.rb:355` |
| Does this define a method? | `redefined.rb:22` has the `attr` family and no `define_singleton_method`; `assigned.rb:350` has neither `remove_method` nor `undef_method`; `plain_shadows.rb:23` has no `attr` family of its own |
| Does this run a string as code? | the four evals of `closed_world.rb:46`, written again in `guarded.rb:180`, `outline.rb:362`, `reflect.rb:1350`; `outline.rb:973` names `RubyVM` and no `Erubis`, `redefined.rb:618` names `Erubis` |
| Does this run a body with another self? | six in `closed_world.rb:43`; `outline.rb:2371` has no `instance_exec` |
| Does this write a constant? | `redefined.rb:1235` has `const_set` and `remove_const`; `spec_constants.rb:29` adds `autoload`; `outline.rb:962` has `const_set` and `autoload` and no `remove_const` |
| Does this build an object with no `initialize`? | `assigned.rb:595` has `Marshal YAML Psych Oj Ox`; `outline.rb:1150` has `Marshal Oj Ox` |

A list answers "is this one of the forms I know". The theorem asks the other question, "is every name here spelled", and withholds where one is not, so a form nobody listed takes types away in place of going unseen.

## Replay

```sh
bin/lean-run --check verification/lean/ShownCallers.lean
ruby verification/lean/shown_callers_test.rb
```

The test holds the model to Ruby. It writes 4,060 tables of one to four sites, over two methods and four values, as Ruby classes and runs them: the calls Ruby made are the calls `Runs` gives in every table (10,199 pairs), and where `Closed` holds, every run of an accepted method is one a site shows (2,451 cases, 68 of them with an accepted method that ran and called by its parameter). It also reads the description of `Closed` a second time in Ruby and compares the two readings in 12,180 guards. Its boundary is public calls on self with one required parameter, and an empty `lib`.

## Decision and next test

Use the four conditions as the specification of any rule that asks callers what a name can be. What the conformance test leaves out is the next thing to try on it: several receivers, inheritance, `method_missing`, blocks, and a reader that builds the table from real source.
The statement for receivers is the next model.

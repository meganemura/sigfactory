# An effect needs its object and its key

Several rules stand on one sentence: nothing else replaces this value.
Each closes it with lists of the calls that could, and reviews keep finding one more.
This entry states the sentence once, proves what follows from it in Lean, holds the model to Ruby, and then reads one rule on main against it.

The result: a write needs two things, the object that owns the value and the key of the write, and a rule may close either.
The proof gives the ways code comes by an object, which are five, and a rule that closes the object must answer all of them.
The rule on main that has this shape answers two in part and one by a list, and 92 of 126 known ways to reach a class get past it.

## The statement

`Rails.application = x` needs `Rails` and the name `application=`.
`@size = nil` needs an object of the class and the name `@size`.
`const_set(:LIMIT, 5)` needs the module and `:LIMIT`, and a call of a class method needs the class and the method's name.

[ShownCallers](22-shown-callers.md) closes the key: the names a parameter can hold are the ones its callers spell.
`verification/lean/HeldObjects.lean` closes the object. A body of the app's code (a def, a block, the inside of a class, the top of a file) comes by an object in five ways:

| Way | In Ruby | Who can say |
| --- | --- | --- |
| self | the body is written on something the object is an instance of, so it can run as the object whoever calls | the booted app's ancestors |
| value | the body reads the object's constant other than as the receiver of a call that keeps it | the texts |
| found | a call the body makes returns an object nobody handed it: `const_get`, `x.class`, `ObjectSpace` | the texts, for the calls on a list |
| handed | Ruby or a library passes the object in: a hook's argument, a block's parameter or self, a variable | a premise |
| passed | another body of the app that has it calls this one, returns to it, or writes a variable it reads | the texts |

They are the forms of an expression, so the proof is an induction over one run: the first body to have the object got it in one of the first four ways, and each later one from a body that had it.
Where a set of bodies is closed under the five, every effect the app's code runs on the object is at a site of one of them, or at a site written on the constant (`held`, `shown`, `unreached`; no axioms).

`verification/lean/ShownEffects.lean` joins the two: a computed name takes a type away only in a body that can have the object, and a name that comes in through a parameter only where a caller spells the key (`unreached`; axioms: propext).
Its example is a pager that runs `public_send(direction, size)` with two callers that write `:first` and `:last`. It could run with a module as self, and the module's constants still stand, since no caller spells `const_set`. With a third caller that computes the direction, they do not.

The model is coarse on purpose: a body that has the object may use it at every site, and may hand it to every body it gives anything to. A reader of the texts can be wrong only by answering too much.
Two things stay outside, and both are premises to print: a library that hands the app the object or runs the effect on its own, and code that runs from a text no reader read.

## Held to Ruby

The Lean file proves what follows from `Has` and `Reaches`. That the two describe Ruby is a claim no proof checks, so `verification/lean/held_objects_test.rb` checks it.
It writes 22,960 tables of up to three bodies out as 53,916 Ruby programs, runs them, and compares the effects Ruby ran on a watched module and a decoy with the ones the model gives: 69,076 effects, equal in both directions.
In 8,991 tables the conditions hold and Ruby never ran the writer; in 622 of them a body outside the holders computes a name or spells the writer, so the theorem says more than a search for the key would.
Lean elaborates 8,488 guards that hold a second reading of the two conditions to their definitions.
Dropping any one of the five ways from the model fails the test, on 1,688 to 3,036 tables.

The test does not ask whether the five ways are all that Ruby has. The sweep below asks that of the 126 known ways that apply to a class of the app: each is one of the five, and two are `value` in a text made at run time (a template, a loaded file).

## The rule on main that has this shape

`lib/sigfactory/given_names.rb` (main fd740359) answers which names a parameter of a class method can hold, for "a class that no text hands on": the same two closures.
Its answer lets a send by that parameter count as the names given, so a wrong answer hides a call by a computed name.

`verification/shown_effects/given_names_forms.rb` has 21 texts around `def self.load(records, direction)` with one written caller that gives `:first`. In 14 the rule answers `[:first]` and Ruby 3.4.10 runs the method with `:sum`.
`given_names_ways.rb` takes each of the 144 ways of [the earlier sweep](../../../verification/own_object_receivers/lookups.md) to the same class ([the table](../../../verification/shown_effects/given_names_ways.md)):

| | Rows |
| --- | --- |
| the rule answers `[:first]`, Ruby also ran `:sum` | 92 |
| of these, by the row's own mechanism | 72 |
| of these, started from `Loader.ancestors.first`, itself one of the 72 | 20 |
| the rule answers nil | 34 |
| the way does not apply to a class of the app | 18 |

By way: 66 lookups, 18 as self, 6 handed by Ruby or a library, 2 in a text made at run time.

The cause is the direction of three lists.

- **A call on the constant.** `KEEPERS` lists the calls that hand a class on, and any other call keeps it. `Loader.ancestors.first`, `Loader.deprecate_constant`, and `Loader.define_singleton_method(:me) { self }` are not on it. The proof needs the other list: a call on the constant keeps the class only where the texts define the method on that class, whose body is then read as a holder, or where it is one of a few of Ruby's that return nothing of the class.
- **Self.** The rule reads `self` in the class's own body. A def on `Module`, a def at the top of a file called in the class body, `const_missing` on `Module`, and `singleton_method_added` on `Object` run with the class as self and are read as code of another class. The condition is the one of [the entry on receivers](22-own-object-receivers.md): every def that lands on an ancestor of the class's singleton class is a holder, and the booted app says which those are.
- **Lookups.** A `.class` call counts against the class whose body holds it, so `Loader.new.class` outside the class is free. `Module.nesting`, the receiver of a rescued error, `Marshal.load`, `eval` of a name put together, and `ObjectSpace._id2ref` are not listed, and a listed lookup is withheld only by the call that follows it: `const_get(name).ancestors.first` passes. No list ends this, so it is a premise with the list as its check for the common forms.

Whether a written type is wrong was not run here. The answer feeds `Assigned#sent`, with types from bodies on and outside a plain project.

## The rule that says every call gives a block

`lib/sigfactory/given_blocks.rb` (main 19b3af35) drops the refusal of a def's own block, handed on as `&block`, where every call of the method that the texts show gives a block.
It is the key side alone: by name, over all the texts, with no question about the receiver.
A wrong answer takes a true finding away: the method runs with no block, and the call inside raises.

`verification/shown_effects/given_blocks_forms.rb` has 17 texts around `def keep(&block)` that ends in `@mutex.synchronize(&block)`, with one written call that gives a block.
In 12 the rule drops the refusal and Ruby 3.4.10 runs the method with no block. Three of the forms were known counterexamples before (a `public_send` of a name put together, an app's own `method`, an operator write); the other nine are new here. Read against the conditions of ShownCallers:

| Condition | What the rule asks | What gets past |
| --- | --- | --- |
| no computed name can be the method | nothing | `public_send("ke" + "ep")`, `method(name).call`, `each(&name.to_sym)`, `alias_method` of two names put together |
| the name is handed to no one | no symbol or string is the name exactly | code in a string: `eval("Lock.new.keep")`, `instance_eval("keep()")`, `class_eval("def again = keep")` |
| every site that runs it gives a block | the call nodes of the name | `lock.keep \|\|= 1`, which reads with no call node, and `super(&nil)` in a subclass's def of the name, where another refusal stays |
| what a site gives is a block | a block, a symbol, a lambda, or `method`, `proc`, `lambda` with no receiver | a `method` or a `lambda` that the app defines |
| the def does not write its block | one binding of the name | `binding.local_variable_set(:block, nil)` |
| no library calls it by itself | a signature names the method | a name a library calls and no signature the app reads declares |

The last row was not asked of the rule, since its answer depends on the signatures an app reads. The Ruby side is sure: Active Job 8.1.4.1 runs a job's `perform` with no block from `perform_later`, the gem ships no signature file, and the signatures that come with rbs 4.2.0 declare no `perform`. Whether the rule then drops the refusal in a booted app with no RBS collection was not run.

The first three rows are the ones the rule for constants already met, and one answer closes each, with no list of forms:

- a text that computes a name where one is taken (a send, a method object, `&` of a value that is no literal, an alias or a definition by call) withholds, as it does for a writer's name;
- every string is searched for the name as a word, as the texts Prism cannot read are searched today;
- every node that can run the name counts: a call, an operator write, an index write, and `super` in a def of the name.

For the fourth row, `method`, `proc`, and `lambda` count only where no text defines a method of that name. For the last, the question is whether a file of a library the app loads calls the name, which the booted app can answer and a signature cannot.
How many refusals the rule still drops on the four applications after that says what the conditions cost.

## What the same statement asks of the other premises

Two premises on main were swept from the interpreter's side: what an instance variable of an object holds, and which body answers a name.
`verification/shown_effects/writers.md` has 221 ways found in CRuby 3.4.5 and five gems, each with the source line and a snippet that ran (`writers.rb`: 221 ok on Ruby 3.4.10).
The count is what was found, not what exists.

| | Rows | On a list that asks this | On a list that asks another question | Read as syntax, or compared in code | Only in `redefined.rb` | No mention found |
| --- | --- | --- | --- | --- | --- | --- |
| A: what `@x` holds | 97 | 48 | 14 | 15 | 0 | 20 |
| B: which body answers | 97 | 50 | 12 | 21 | 1 | 13 |
| C: the same through a gem | 27 | 5 | 1 | 1 | 5 | 15 |

The lists are the constants of `closed_world.rb`, `assigned.rb`, `given_names.rb`, and `outline.rb` on main fd740359. A name on a list says nothing of whether a rule asks that list where it needs to, and an unlisted row is not a hole by itself. Three shapes matter for the conditions:

- **The object is replaced, not written.** A copy, a revived object, or one made by a method of a core superclass is an object of the class that no visible `new` built: `Time.at` and `Time.now` on a subclass of Time, `date + 1` on a subclass of Date, `Thread.start`, `Hash#merge` on a subclass of Hash, `raise error, "message"`. A premise that the objects come from `new` has to name these, or ask that the class has no superclass of Ruby's that builds its own.
- **The class that changes is the argument.** `append_features`, `prepend_features`, `extend_object`, the mix hooks, and `Marshal.load` of data with an extension mark. A list of receivers does not see them, which is how a module that prepends itself by `prepend_features(Crate)` got past the reading of initialize.
- **A body runs on another receiver with no table changed.** A bound method, `instance_exec` of a method's proc. For the model this is `self` again: the holders of an object are the bodies that can run as it, not the defs of its class.

The lists that ask one question differ in eight places on main (mixers, writer macros, calls by name, method objects, bodies run with another self, loader hooks, loaders, definers); `writers.md` names each.
These are leads for a replay, not counterexamples.

## Replay

Ruby 3.4.10 and Lean 4.36.0, from the repository's root. `GEMS` is a gem path that holds Active Support 8.1.4.1, Active Record, Active Job, GlobalID, Zeitwerk, and json 2.9.1, followed by Ruby's own.

```sh
bin/lean-run --check verification/lean/ShownEffects.lean      # compiles the three files
ruby verification/lean/held_objects_test.rb                   # about 80 s
GEM_PATH=GEMS ruby verification/shown_effects/writers.rb

# from a checkout that has the rule, in its bundle
bundle exec ruby -Ilib PATH/given_names_forms.rb
bundle exec ruby -Ilib PATH/given_blocks_forms.rb
WAYS_GEMS=GEMS bundle exec ruby -Ilib PATH/given_names_ways.rb
```

## Decision and next test

The statement is the shared premise: a type that stands on "nothing replaces this value" names the object and the key, and says which of the two it closes and by which of the five ways.
The rule for a parameter's names should not answer on its three lists as they are; the two conditions above replace them, and after that the 14 texts and the 92 rows should read `none`, with the control still `[:first]`.
The rule for blocks should ask the three questions above before it drops a refusal; after that its 12 texts should read `none`, with the two controls still dropped.
One answer to "which bodies can have this object" would serve that rule, the candidate for a library module's readers, and the check of who can redefine a method, in place of a list in each.

Next is the instance for instance variables: the object is any object of the class, so the holders are the bodies that can run as one, and the first table of `writers.md` is the list of what its reader must answer.

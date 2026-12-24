# Settled values: seventeen rules, their conditions, and what gets past them

Each rule types a value from what the texts and the booted app settle together.
The cases here ask one question of each: which code, written in plain sight,
gives another value than the type says. Every value in a case comes from Ruby
itself, and a case counts only beside a control that has a type.

| Rule | Forms | What was found |
|---|---|---|
| A constant whose class the text and the boot settle | shop_cases, "a constant ..." | One: the class of `X.new` is itself a constant written on a branch (`Pause = ENV["A"] ? ::Rest : ::Pause`). |
| A def whose text alone says what it gives | plain_cases, `ends` | Nothing in 34 forms. |
| A local after a test of its class | plain_cases, `tests`; shop_cases, "a length of time ..." | Nothing in plain sight. |
| Variables that a test's `setup` writes | setup_shop_cases | One: `test_helper.rb` opens `ActiveSupport::TestCase` again and writes the variable there, in `setup { }` or in a def. The type of the class below leaves that write out. |
| A module mixed in apart from the classes | apart_cases | Main with an `include` of its own (`def self.include(one) = Note.include(one)`, then `include Enumerable`), `append_features` of Ruby's module written by the app, and a `Class` or a `Class.new` of the app's own. |
| An `include` in a spec that is RSpec's matcher | shop_cases, "... in class_eval" | Nothing new: the rule counts more mixins than before. Four forms were missed before it too: an `include` whose value is used, but on a class (`Note.class_eval { puts include(Loud) }`). |
| A private method called by its own class | plain_cases, `private` | Nothing in 18 forms, in an app or a gem. |
| Readers of `CurrentAttributes` | shop_cases, "Now ..." | Three: a write in a template, a write in a string that is run, and the Hash that `reset` gives. |
| A `class_methods` block | shop_cases, "a concern ..." | One: a concern that includes the concern brings its `ClassMethods` to another class. |
| A method put on one object | plain_cases, `one object` | Nothing in 13 forms. |
| `self` handed on by a module's method | shop_cases, "a method object ..." | Four: `public_method(:x)`, `singleton_method(:x)`, and a name in parts given to `method`. |
| Questions that every value answers alike | question_cases | Nothing in 68 texts put to `EveryValue` itself. No question has a type in the booted shop, whose `config/application.rb` loads a computed path. |

## One way out for each cause

- **A class held by a constant.** Take the name of `X.new` only where a `class`
  statement writes it, or where its one write is a bare constant. A write that
  chooses by a condition gives no type, as it does for the constant itself.
- **A test's variable.** A class of a library that the app opens is above its
  subclasses like a class of the app: join what the texts write there, or take
  the type away from every test class that holds the name.
- **A mixin apart.** Ask the texts for a def of `append_features`, `included`,
  `extend_object`, or `prepend_features` on the module, and for a class the app
  writes under the name `Class`, not only for an assigned constant.
- **An include in a spec.** Take it for the matcher where it stands in an
  argument of `to`, `not_to`, or `to_not` on a call of `expect`, `is_expected`,
  or `expect_any_instance_of`. Everything else mixes in.
- **A reader of current attributes.** Count the writes of templates with the
  others, take the class away where a string that is run may name it, and take
  the Hash of `reset` for one that the code may change.
- **A concern through another.** The hosts of a concern are its own and those of
  every module that includes it, closed over.
- **A method object.** Take the module away for any call that gives a Method
  (`method`, `public_method`, `singleton_method`, `instance_method`), sent or
  not, unless its one argument is a literal name of another def.

## Running the cases

`bundle exec bin/probe verification/settled_values/plain_cases.rb` runs the plain
ones; `PART` picks a part. The files with `shop` in their name run one form a
booted shop, named by `ONLY`, since forms in one shop hide each other: a form that
is held takes the types of its neighbours away too.

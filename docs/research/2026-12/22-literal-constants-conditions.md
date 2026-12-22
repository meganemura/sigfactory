# Under which conditions is the type of a literal constant right?

The candidate rule for constants written with a literal (`SIGFACTORY_LITERAL_CONSTANTS=1`, off by default; its own entry is `docs/research/2026-12/22-literal-constants.md` on the candidate branch) was read at 89738634, and again at 522b7843, before any hand-over, by someone who did not write it.
This entry states what the rule must show, checks each of its conditions against that, and records what the conditions miss.

The result: the conditions cover what Ruby's own source says a read can return, with three families left open at 89738634: 16 forms kept their type in the rule, and 15 of them were run in Ruby 3.4.10 and gave a value of another class. At 522b7843 one family is closed and 13 forms still keep their type.
Each family closes with one rule, and none needs a longer list of forms.
Two of the three premises about libraries cannot be shown from the texts, and one hook of Ruby can watch them at run time.
No default changes here, and nothing is claimed about a target application.

## The claim

For a constant `P::N` that the rule types as `T`:

> Each read that the checker resolves to the declaration `P::N: T`, from the first read during the boot to the last, gives a value of `T` or raises.

The rule proves more than this, on purpose: it decides once per last name `N`, over every owner, so which class answers a read and when does not matter.
That stronger statement is what makes the proof short, and it is also why the first premise below is stricter than a run needs: a library that holds `Struct::N` breaks "no library holds a constant named N" and breaks no read, since no typed read looks through `Struct`.
A later version can ask only about the modules a typed read can look through. Nothing here depends on it.

## What a read can return

A read returns an entry of a constant table, after an autoload has run, or what `const_missing` returns.
In CRuby 3.4.5 the entries of a table change in three places, and the list is short enough to read whole.

| Change | Where | Who reaches it |
| --- | --- | --- |
| A new or replaced entry | the static `const_set` of `variable.c` | `rb_const_set` (an assignment, `Module#const_set`, the `class` and `module` keywords, `rb_define_const` from native code), and the registration of an autoload. Both call `const_added` after. |
| A removed entry | `rb_const_remove` | `remove_const`, and an autoload whose file did not define the name |
| A whole table copied or shared | `class.c` | `dup` and `clone` of a class copy it, an include shares it |

A copy holds the values the original held, and a removal alone gives no wrong value: the next read raises or goes to `const_missing`.
So the proof has three obligations.

- **O1, entries.** Every entry named `N` that a typed read can find holds a value of `T`. An entry comes from (a) the app's code as Prism reads it, (b) code the app runs from a string or a file that Prism did not read as Ruby, (c) a method that takes the name, called by the app, or (d) a library or native code.
- **O2, the fallback.** `const_missing`, where a typed read can reach it, raises.
- **O3, the literal.** The expression written gives a value of `T`: `[1].freeze` is an Array only while `freeze` is Ruby's own.

## Which condition carries which obligation

The candidate's conditions, in short, with the obligation each one carries:

| Condition | Says | Carries |
| --- | --- | --- |
| C1 texts | Every Ruby file, template, and file with `<%` is read; the rest is searched for the name | O1a |
| C2 load | A `load` of a path that is not one of the texts takes every type | O1b |
| C3 writes | Every form that writes `N` counts as a write, and all writes give one type | O1a, O1c |
| C4 the name spelled | `N` as a string or a symbol outside a read-only call takes N's type | O1b, O1c |
| C5 a writer spelled | The name of a method that writes a constant or runs a string, spelled anywhere, takes every type | O1b, O1c, O2 |
| C6 a computed name | A computed name where a method name is taken takes every type | O1c |
| C7 a computed text | An eval of what is no literal takes every type | O1b |
| C8 methods of the value | A definition of `freeze`, `+`, `-`, `*`, or a `using`, takes the types that stand on them | O3 |
| C9 the booted app | The value's class, no module outside the app holds the name, no `const_missing` of the app's own | O1d, O2, O3 |
| P1 (premise) | No library holds, writes, or removes `N` at another time than the booted app showed | O1d, O2 |
| P2 (premise) | The app hands no library a name it put together in place of spelling it | O1c, O1d |
| P3 (premise) | A computed `require` loads one of the texts or a library's file | O1b |

The design is sound in its shape: a write needs either the constant's name or code, C4 and C5 ask for both by spelling wherever they stand, and C6 and C7 withhold where the app computes one.
What is left open is where a spelling is not looked for, and where a file is not read.

## What the conditions miss

Each form below keeps the type in the rule (`rule_forms.rb`, `file_forms.rb`) and gives another value in Ruby 3.4.10 (`ruby_forms.rb`, `delegate_forms.rb`). The first and the third family are open at both heads, and the second was closed between them.
The premises hold as worded in every one: the app spells the code, or the file is the app's own.

### A string of code, handed to something that runs it

The rule compares a whole string with a writer's name and searches it only for `N =`.
A string that holds code is neither.

| Form | Reader gives |
| --- | --- |
| `def_delegator "Hole.const_set(:KEPT, :late)", :to_s, :boom` (Forwardable) | `:late` |
| `def_single_delegator` with the same string | `:late` |
| `delegate :to_s, to: "Hole.const_set(:KEPT, :late)"` (Active Support 8.1.4.1) | `:late` |
| `delegate_missing_to "Hole.const_set(:KEPT, :late)"` | `:late` |
| `trap("USR1", "Hole.const_set(:KEPT, :late)")` | `:late` |
| `trace_var(:$x, "Hole.const_set(:KEPT, :late)")` | `:late` |
| the same call with a string that spells neither the name nor a writer (`Hole.public_send(Hole.public_methods.grep(/onst_s/).first, c, :late)` over `Hole.constants`) | `:late` |

A Shift_JIS source file gives the same hole by another road: the rule reads its bytes as UTF-8, a two-byte character that ends in a backslash turns the code after it into the inside of a string, and `Plan.const_set(Plan.constants.first, 'x')` there keeps `Plan::LIMIT: Integer` while Ruby gives `"x"`.

**One rule closes it.** Search every string of a Ruby text as the rule already searches a template: for a writer's word, which takes every type, and for the name, which takes its own.
`string_search.rb` runs that search on the strings above: all are caught, the one that spells no name by the computed `public_send` in it, and three ordinary receivers of a delegation (`"self.class"`, `"@user.profile"`, `"Rails.application.config"`) are not.
Adding `def_delegator`, `trap`, and the rest to a list of calls would close seven forms and leave the eighth.

### A Ruby file that is skipped without a word (closed at 522b7843)

| Form | Rule keeps | Ruby |
| --- | --- | --- |
| A Ruby file over 1 MB with a computed `const_set` | `Integer` | runs it: `"x"` |
| `db/seeds.rb` over 1 MB with a plain `Plan::LIMIT = 'x'` | `Integer` | runs it: `"x"` |
| A NUL byte in the first 200 bytes, after the write | `Integer` | reads up to the NUL and runs it: `"x"` |

At 89738634 the size and the NUL were asked before the file's kind, so a file that is Ruby by its name was dropped as if it were an asset. At 522b7843 a file that is Ruby by its kind is always read, and all three rows give no type.

What stays is the encoding: the bytes are read as UTF-8 whatever the file names, and bytes that are not valid there are replaced without a word. **One rule closes it.** Where a Ruby file cannot be read exactly, by a magic comment that names another encoding or by bytes that are not valid in the one it has, every type is withheld, as for a file Prism refuses.

### `load` reached by its name, or through a library's loader

C2 sees a call of `load`. The file below is not Ruby by its name and spells no constant, so it is searched for `N` only.

| Form | Reader gives |
| --- | --- |
| `method(:load).call("config/limits.rules")` | `:late` |
| `%w[config/limits.rules].each(&method(:load))` | `:late` |
| `Kernel.instance_method(:load).bind_call(self, "config/limits.rules")` | `:late` |
| `import "config/limits.rules"` in the Rakefile (rake 13.2.1) | `:late` |
| `eval_gemfile "gemfiles/extra.gemfile"` in the Gemfile | not run in Ruby here; the rule keeps the type |

**One rule closes it.** Decide what is Ruby by the content: read as Ruby every file under the root that Prism parses without an error, whatever its name, and search the rest for the name and for a writer's word, as a template is.
Then no list of the ways to load a file is needed, since a file under the root that holds code is read wherever it is loaded from.
The narrower alternative, `load` spelled as a symbol or a string counts as a writer's name, closes the first three rows and neither of the last two.

### Smaller ones

- `send(:using, R)` activates a refinement that the `using` check does not see: `[1].freeze` then gave 7. It needs a library's refinement of `freeze` or of arithmetic, since one in the app's texts is caught by its `def`.
- `attr_accessor :freeze`, `delegate :freeze`, and `class_attribute :+` on a class of Ruby's define the method without a `def`. The booted app catches them when they run before the facts are read, and nothing catches one that runs later.
- A template that opens `class N` with the keyword is not searched for that form.
- C6's own list has no `def_single_delegator`, `single_delegate`, or `add_observer(object, name)`: with a computed name each runs a method by it (`Observable` gave `:late`). These fall under P2 once P2 is worded as below. Until then they are forms the rule does not ask about.

Checked and not gaps: a computed `Struct.new` name (it writes `Struct::N`, which no typed read looks through), the calls the rule lists as read-only, and a constant behind `ActiveSupport::Deprecation::DeprecatedConstantAccessor` (its `const_missing` is seen in the booted app).

## What the premises must say, and what can watch them

P2 as worded names one of three sources of a name that no text spells.

1. Put together: `"const_" + "set"`, `"#{prefix}_LIMIT"`.
2. Reflected: `Hole.constants.first`, `Hole.public_methods.grep(...)`, `__method__`.
3. From outside the texts: the environment, a file, the database, a request.

The form with no name spelled above uses the second source only, and P2 as worded does not exclude it.
P2 should say what the proof uses: *the app hands no library a value that the texts do not spell and that the library then uses as the name of a constant, as the name of a method, or as code.*

No reading of the texts can show P2 or the write half of P1: a library may do anything with a value it is given.
They can be watched. `Module#const_added` runs after every new entry of a constant table, since both callers of the static `const_set` call it, and `const_added.rb` confirms it for an assignment, a path assignment, `const_set`, a send of it, the operator and multiple assignments, a rescue and a `for` target, the `class` and `module` keywords, a named `Struct`, an autoload, and the strings handed to `def_delegator` and `trace_var`.
It does not see the table that `Class#dup` copies, which holds the same values.
So a run-time review can prepend a watcher to `Module` before the app loads and report every entry named like a typed constant whose value is not of the type, whoever wrote it, native code included.
That turns P1 and P2 from sentences into premises with a falsifier, for the runs observed. It is evidence, never a proof, and it belongs in the run-time review of the change that turns the switch on.

P3 already stands on main as the second half of `ClosedWorld::METHOD_PREMISE`.

## When are the callers a text shows all the callers?

The rebuilt rule no longer asks the callers of a method what a computed name can be, and two of four applications lose every constant to one line each: `class_eval` of a string with an interpolated name in a class macro, and `public_send(direction, size)`.
In the measurements of the candidate's entry those two applications carry 43 of the 106 calls gained.

Take a method `m` with a parameter `p` that a dynamic form in its body uses as a name.
The claim wanted: each time the body runs, `p` holds one of the literals written at `p`'s place in the calls named `m` in the texts.
It holds under these conditions.

- **K1, the name is not handed on.** `m` is spelled nowhere as a symbol or inside a string, in any text, template, or other file, and no `alias` names it. A symbol can reach `send` through anyone.
- **K2, every call spells the value.** Every call named `m`, on any receiver, templates included, gives a literal at `p`, with no splat, double splat, or forwarding before it. Where the form puts the value into code, each literal is a plain identifier, so it cannot carry code of its own. A `super` in a def named `m` is a call of `m`: with arguments it must spell the value, and bare it hands on its own parameter, which must then meet K4.
- **K3, no computed name can be `m`.** No place in the texts takes a computed method name or runs a computed text, except a form that this same argument closes to names that are not `m`.
- **K4, the parameter is what was passed.** `p` is a required positional parameter, so a call without it raises before the body runs, and nothing writes or changes it before its use.
- **K5, nobody calls `m` on their own.** `m` is not an operator, a setter, or a name that Ruby or a booted library calls on an object it is given. Two checks carry most of this: `m` is not among the names CRuby's own source calls, and no file of a booted library spells `m`.
- **L (premise).** A library calls a method of the app by a name its own files spell, by a name the app's texts spell, or with the arguments an app's call of that name gave.

K3 looks circular and is not: the proof is an induction over the dynamic calls of one run, in the order they happen.
The first dynamic call of a run was reached by calls the texts show, so its name is one of the literals; each later one was reached by calls the texts show and by earlier dynamic calls, whose names were literals that name no method under this claim.
So the forms can be accepted together: the largest set in which no form's literals name the method around another.
A form whose pattern adds to the name, as `"#{name}="` does, is asked with the names the pattern makes.

The counterexamples that sank the earlier version, which asked the callers, each break a condition here: a hook that Ruby calls with a name (`method_added`), a job's `perform` reached through `perform_now`, a setter, and a `===` that `case` calls all break K5, and a call from a template is a call under K2.

L is a premise of the same kind as P2, and it has a falsifier of the same kind: a trace of the calls of `m` whose caller is no call named `m` in the texts.

This is a rule of its own, with its own switch and review, not a part of the constants rule.
A class macro with an unusual name is likely to pass. A method named `load` fails K5: libraries call that name on objects they are given, and the texts do not show that its class is never one of them.

**A road that was refused.** With the string search above in place, a constant can only be written through a name or code that no text spells, so C6 and C7 guard against the app's own unspelled names alone. Dropping them would bring the 43 calls back at once, and would add a premise about the app's own code: that its computed names never name a writer. The rule today needs no premise about the app's code, only about libraries, and that is worth more than the calls.

## Costs noticed

- `Dir[...].each { |f| load f }` takes every type, since the path is a block's parameter. Reading files by content, as above, makes the check on `load` unnecessary and gives these back.
- A line `KEY=value` in a file such as `.env` takes the type of a constant named `KEY`.

## Replay

Ruby 3.4.10, from a checkout of the candidate at either head with its bundle installed, with `PATH` standing for `verification/literal_constants_conditions` of this entry's branch:

```sh
bundle exec ruby -Ilib PATH/rule_forms.rb     # KEPT: the rule still writes the type
bundle exec ruby -Ilib PATH/file_forms.rb     # what the rule keeps for each folder
bundle exec ruby -Ilib PATH/string_search.rb  # the proposed search on the strings of the first family
ruby PATH/ruby_forms.rb                       # what Ruby gives for each form
ruby PATH/delegate_forms.rb A3                # needs activesupport; also A4
ruby PATH/const_added.rb                      # what the hook sees
```

A form is a hole only where the rule says KEPT and Ruby gives a value that is no Integer.
`rule_forms.rb` holds controls for both directions: forms the rule already withholds, and one (`:load.to_proc`) that Ruby itself refuses.
Every application name is invented.

## Decision and next test

Do not turn the switch on from 522b7843. Three rules come first: strings searched as templates are, a Ruby file that cannot be read exactly takes every type, and files read as Ruby by their content.
After them the forms of this entry should all read `none`, the controls should not move, and the count of typed constants on the four applications says what the rules cost.

P1 and P2 stay premises. Word P2 as above, keep both in what `sigfactory assumed` prints, and give the run-time review the `const_added` watcher before the switch is considered for a default.

Closed callers is the next statement to prove, and it shares its shape with the premise that every type from a def body already takes: the texts show every definition, and here every caller. One trace model can carry both, and a proof of the induction over dynamic calls belongs in Lean beside it.

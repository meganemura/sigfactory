---
name: sigfactory-soundness-hunt
description: Hunt for soundness holes in sigfactory, where the type it writes does not hold a value the code gives at run time, and keep each one as a case in test/probes. Use to work through the soundness queue of merged changes, after a change that types a new shape has merged or before it merges, when you attack a typing rule's premises, or when you add or run bin/probe cases.
---

# Hunt for soundness holes and keep them as probes

Work from the sigfactory root. Read [the repository instructions](../../../AGENTS.md) and [the known counterexamples](../../../test/probes/README.md). The head of `bin/probe` has the case form, and the head of `bin/probe-variants` has the catalog.

## What counts

sigfactory's rule is that what it writes about a value, a class or an interface, is true of every value the code can hold there, and the rest is `untyped`. A hole is a run-time value that the written type does not hold. A hole is worse than a miss: `untyped` is always sound, so a change that leaves more `untyped` is never a hole.

`bin/probe` gives one verdict for each case and checker:

| Verdict | Meaning |
|---|---|
| `ok` | the type holds the value |
| `HOLE` | it does not: a counterexample |
| `untyped` | nothing to check; sound |
| `typed` | the case gives no expression to check with |
| `raised` | the expression raised, so there is no value |
| `error` | sigfactory failed or wrote no such target |

A union with `nil` is sound when the run gives `nil`. Read the value before you call a row a hole.

## 0. Take the next change, and keep going

A change merges on green CI. When it gave, changed, or took away a type, the Reviews workflow opens a `queue: soundness` issue for it, which stays open until someone has hunted it. Work through that queue one change at a time with `bin/queue`, so two agents never review the same change:

~~~sh
ruby bin/queue soundness next --claim --as NAME   # exits 3 when nothing is free
~~~

If it exits 4, the token may not write the claim comment: stop and tell your user what it printed, and never work on an item without a claim that succeeded. Then run steps 1 to 5 on that change. NAME is the GitHub account the comments are posted as, never a team role: the issue is public. The hold lasts a day; run `ruby bin/queue soundness claim NUMBER --as NAME` again to extend it. Write the notes the same way: name the branch that keeps the cases, not who wrote them. When the hunt ends, with each hole reported and kept as a case:

~~~sh
ruby bin/queue soundness done NUMBER --as NAME --note "No new hole; cases in test/probes/KIND/."
~~~

`done` closes the issue; when the new cases are on a pull request, give `--pr N` and put `Closes #NUMBER` in it, so the issue closes as it merges. Leave it open while a hole the change made is not fixed: hand the change back with `ruby bin/queue soundness release NUMBER --as NAME --note "..."`, naming the hole. Then take the next change. When `next` finds nothing free, hunt main as a whole (step 2 on the rules that merged last) and look at the queue again.

## 1. Read the change

Find the rule that the change adds or widens. For each type it now writes, write down its premises: what must be true at run time for the type to hold. Typical premises:

- Who can replace the method that the type reads: a reopening, `define_method`, an alias (including aliasing `class_eval`/`module_eval` onto a method-object maker name such as `method` or `instance_method` and calling it with no argument), `prepend`, `include` or an app superclass overriding a method guarded only by an own-class check (such as `own_dup` on a model), a `def` inside a concern's `included` block (which `Outline.of` does not record as a literal def on the including class), `extend` on one object, a singleton method, a refinement, a string given to `eval`, `class_eval`, or `instance_eval`, or a hook that reaches the receiver indirectly without naming `self` (such as `config.before { extend M }`, `config.before { define_singleton_method(...) }`, or `example.example_group_instance` in RSpec).
- Who can write the instance variable: another method, a module mixed in later, `instance_variable_set` and its spellings, a block that runs on the object (including a `def` or `lambda` inside a template when the scanner skips those subtrees), a default parameter expression in `initialize` reading an unset ivar before `super` or the body runs (when parameter scanning is gated on `reader?`), a revived object (`Marshal`, `YAML`), a subclass.
- Which calls the rule counts: a call through `send`, `public_send`, `method(...).call`, `bind_call`, `Symbol#to_proc`, a constant alias (`D = C`, `::Object::C`), or a class found by name.
- How `self` or a receiver reaches another call: a local alias (`me = self; allow(me)`), an assignment expression whose value escapes directly (`other = (t = ERB.new(...))` or `-> { t = ERB.new(...) }.call`), in-place mutation of a forwarded parameter (`args[0] = ...` or `tpl.replace(...)` bypassing local-write checks), `itself`, `tap { |o| ... }`, `binding.receiver`, or `eval` inside a hook, which bypass checks that look only for a literal `self` node, reads/writes of the assigned local, or a list of dynamic method names.
- Which control flow it follows: `break` and `next` in a block, `rescue`, `ensure`, `retry`, an early `return`, a callback that rolls back.
- Which library behavior it takes as given: the type a library method returns for each argument, a hook that runs first, a value the library replaces.
- Which names it trusts: a list of core methods taken to neither yield nor return self, or a maker called with no argument, holds only while no text defines or aliases that name (`alias puts tap`, `singleton_class.alias_method :instance_method, :class_eval`), under any owner.
- Which receiver answers: a model-level call goes through `all`, so a default scope or an association scope that calls `extending`, or a model that defines its own `all`, answers before the library does.
- What a template returns: a `.ruby` template, and a `return` in an ERB template or an inline text, make `render` give that value instead of a String.
- Which library behavior it takes as given: the type a library method returns for each argument (including an `untyped` parameter matching a narrower overload when the library accepts another shape at run time, such as passing an `Array` to `first_or_create`, `create`, `new`, or `build` and getting an `Array` back, or splatting a `Record` `{ status: untyped }`, `Tuple` `[untyped]`, or `Union` `Hash[Symbol, untyped] | Hash[Symbol, Integer]` past an `Array`/`Hash`-only untyped-member check), a hook that runs first, a value the library replaces.

A rule that types only a listed set of shapes (an allowlist) is easier to check: check that every shape outside the list stays `untyped`, then attack the shapes on it.

## 2. Attack each premise

1. Start with the catalog. `bin/probe-variants` writes one case for each known way that code elsewhere can replace a method or write a variable:

   ~~~sh
   ruby bin/probe-variants --source seed.rb --target Owner#name [--ivar @x] > /tmp/v_cases.rb
   bundle exec bin/probe --ref BRANCH --base main /tmp/v_cases.rb
   ~~~

2. Then let a program change the cases you have. `bin/probe-mutate` edits them in one to three places, such as a write moved into a `case` with `in` or a def moved into a module, and holds every value of the run against its type:

   ~~~sh
   bundle exec bin/probe-mutate --seconds 300 test/probes/KIND
   ~~~

   Read its last line: a run whose programs had few typed places shows little, and one with no finding clears no rule. Give it cases whose control is typed.

3. Then write your own cases for the premises the catalog does not reach. Look at the folders of `test/probes/` for the families found so far, and try each family's shapes on the new rule. A shape that broke one rule often breaks the next one.
4. Keep each case small: invented code, one class or two, one run-time expression. A case is `[name, source, expression, target]`, where the target is `Owner#method`, `Owner.method`, or `Owner@ivar`:

   ~~~ruby
   CASES = [
     ["G prepend", "module M\n  def x = \"s\"\nend\nclass C\n  def x = 1\n  prepend M\nend\n", "C.new.x", "C#x"],
   ].freeze
   ~~~

5. A hole that needs a booted Rails app (an association, a callback, an RSpec group) goes in a file that sets `SHOP`, which runs its cases in one copy of the fixture shop. Write the value as a literal of Ruby's own classes, or as `Instance[%w[...]]` with the ancestors of an app class. `test/probes/README.md` has the form.

## 3. Confirm at run time

`bin/probe` runs the expression in a fresh Ruby and checks the value with RBS's own run-time type check. Before you report a hole:

- Run the case on the change and on its base. `--base REF` prints only the verdicts that differ:

  ~~~sh
  git fetch origin main && git branch -f main origin/main
  bundle exec bin/probe --ref BRANCH --base main /tmp/my_cases.rb
  bundle exec bin/probe --base main test/probes/KIND/casesN.rb
  ~~~

- Run both checkers. `bin/probe` runs Steep and scarp unless `--checker` names one, and they can differ.
- Sort each hole: new in the change (a regression), or already on main (a known hole that the change did not close).

## 4. Keep the case

Every counterexample becomes a case in `test/probes/`, also one that main still fails. CI's `probes` job runs every case on each change and its base, and fails only where a `HOLE` or an `error` is new, so a known hole does not block other work, and a change that closes it shows the case as gone.

1. Cut a branch from the newest main.
2. Add the case to a file of its kind, `test/probes/<kind>/casesN.rb`, or start a new folder for a new kind. Start the file with a comment that says what the cases attack.
3. Run the file with `--base main` as in step 3.
4. Collect the cases of one hunt in one branch and hand them on in one pull request. A branch that only adds cases changes no output of the gem.

## 5. Report

Tell the author of the rule, with each hole: the case name and file, the source, the type sigfactory wrote, and the value the run gave. A hole found after a change merged is fixed forward on main by the author of that change, and the case in `test/probes/` shows when it is gone.

## Shared tuples

When a guard tracks changes to a tuple inside an array, repeat the probe with parallel assignment. Slice the outer array and shift the inner tuple through the slice. Compare with a direct shift, a single assignment and a read-only slice. Use distinct element classes so the change is visible in the result.

## Traps

- A single assignment to a SQL string does not fix the column names of an `exec_query` result. Try appending a column suffix through an alias, a helper and a container. Compare direct mutation and an unchanged query. Test both `Box.new(row)` and bare `new(row)` inside a class method. The bare call can leave the writer untyped and hide a mismatch in the explicit call.

- `--base main` reads your local `main` branch. Update it first (`git fetch origin main && git branch -f main origin/main`), or the base is stale and old holes look new.
- `--ref` with an old commit and a `SHOP` file can fail, because the shop case loads this checkout's `test/test_helper.rb` with the old `lib/`. Test an old commit from a worktree (`bin/worktree REF`) with the new `bin/probe` copied in and a fresh `SIGFACTORY_PROBE_CACHE`.
- The row cache sits in `~/.cache/sigfactory/probe` by default. Keep it on the local disk: a cache of many small files on a network folder is slow and can hit the folder's file limit.
- A `SHOP` case finds its row by `Owner#name`. Rows that sigfactory names itself, such as an RSpec group, take a `*` in the owner (`Sigfactory::Specs::Group*L8#y`, the group opened on line 8).
- `--ref` also fails on a `SHOP` file when the branch changes the facts format, since the copied shop's facts no longer parse. Run `bin/probe` in a worktree of that branch instead.
- A `SHOP` file runs all its cases in one copy of the shop, so one case that triggers a whole-suite bailout (such as `@__memoized` in a spec file) turns every other case in that file `untyped`. Keep suite-wide bailout checks in a separate file.
- A case that raises gives `raised`, not `HOLE`. Make the expression return the value the type reads.
- The checkers solve a block's type from the value its body ends with and read no `next`, bare or with a value, nor a lambda's `return` (`test/probes/next-values`). A rule that types a call with a literal block from the checker's type of it must keep such a block out, or the def is untyped as a whole (`NextValues`). Try `next` and `break` in every block a new rule reads.
- `bin/probe --base main` reports `HOLE` and `error` together in its summary (`base has N HOLE or error`). Always run `bin/probe` without `--base` once on a new file so a bad `SHOP` anchor or other `error` is not mistaken for a `HOLE`.
- A splat is never typed by its own type alone. Try a record (`{ k: untyped }`), a tuple (`[untyped]`), and a union with an untyped arm for every rule that reads an argument: the checker matches each member against the parameter it fills, and an untyped member fits any overload. `bin/probe --shop-run` with the error cut by `last(3)` hides the cause; print more of the output to read it.
- An interface sigfactory writes for a value must pass RBS::Test: every method public on the value, and each overload callable with the Ruby parameters (`test/probes/unsaved-interface`). `(*untyped, **untyped)` is not callable on a method that takes no arguments.

- A research switch is set for the run with `--env NAME=1`; the case file names the switch in its header, since CI runs the cases with every switch off. Run each switched case with the switch off too, as the control.
- In a plain project another rule can hold a method that the rule under test lets go, so a plain case stays `untyped` and hides the hole. Call the rule's own entry point on the same text (as `Redefined.definitions`), or put the case in a `SHOP` file under `app/`.
- Two switches can read the same shape (a string macro and an interpolated eval both read `class_eval` of an interpolated string). When a hole is fixed in one, run its cases with the other switch on.
- A writer typed `[Value] (Value) -> Value` prints as `Value`, and `bin/probe` calls that a hole even when it holds. Compare the run-time value with the argument the caller passes.
- A shop initializer that names a constant of a framework part at boot (`Mail::Message`) can stop the boot; wrap it in `ActiveSupport.on_load(:action_mailer)`. A setter cannot be an endless def (`def x=(v) = ...` does not parse).
- An action runs without its route too: `Controller.action(:name).call(env)`, `dispatch`, `process`. A rule that reads the routes must count those.

## Improve this skill

After the hunt, follow [Keep a skill current](../README.md#keep-a-skill-current): add each new family of holes to the premises in step 1, add each shape that `bin/probe-variants` should try to its catalog, and add the traps you hit.

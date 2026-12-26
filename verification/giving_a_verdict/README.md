# Giving a verdict on a typing rule

How to say, for one commit, whether the types a change writes are true.
[The skill for the hunt](../../.agents/skills/sigfactory-soundness-hunt/SKILL.md) has the premises, the catalog, and the traps. This page has what a verdict adds to it, and the tools of this branch.

## What a verdict says

- **CLEAR and the full SHA.** The diff was read, each premise that it adds was attacked, and no type was found that is wrong on this commit and right on its base. The verdict says what was not tried, and whether the rule may act without a switch.
- **HOLD and the full SHA.** At least one written type does not hold a value that Ruby gives, and the base does not write it. The smallest program, the type, and the value stand beside it.
- **A note.** The base has the same wrong type. It is reported and kept as a case, and it holds nothing back.

A verdict is for that commit alone. A later commit has none until its difference was read, and after a repair the forms that were wrong, the ones beside them, and the controls run again on the new commit.
`untyped` is never wrong. A type lost is a cost to name, not a reason for HOLD.
Whoever wrote a rule, or its repair, does not give its verdict.
"By reading alone" is said where nothing ran.

## Many forms, fast

1. **The rule's own class first.** Most rules are pure: a text in, places or names out. Ask it with some hundred texts in one Ruby process, in seconds, and look at the answers that surprise you.
2. **Plain projects.** `bin/probe` runs about three small projects a second on four cores. Write the forms as a product: ways to write the value, times places where it is read, times ways that other code can change it.

       bundle exec bin/probe --checker scarp --sigfactory CHECKOUT my_cases.rb
       bundle exec bin/probe --checker scarp my_cases.rb

   The first line asks another checkout, the second this one. Run the forms that matter with Steep too.
3. **Random forms in one project.** `../guards_at_random/run.rb` puts methods together at random, lets Ruby run each, and compares. One project of 250 methods takes about half a minute; above some hundred classes it gets very slow.
4. **One booted shop for many forms.** `../class_checks_attacked/run.rb CHECKOUT forms/FILE.rb` boots one copy of the shop, calls the methods with Ruby, and prints the written type beside the value. 45 to 100 seconds a run, two or three at once. `shop_rows.rb` beside this page prints every decided row of a `SHOP` case file.
5. **What `check` leaves out.** `../missed_nils/run.rb` is for changes that take findings away: a mistake is planted, and `check` has to report it.
6. **Lean.** Compile the file in an empty folder with the version that `lean-toolchain` or the workflow names (`lean -o Promises.olean Promises.lean`), look for `sorry` and `axiom`, and print `#print axioms` of each theorem. Then read what the theorem says, not its comment, and write small programs that meet its conditions and break what the text around it promises. `../promises_attacked/` is an example.

## Traps that cost the most

- **Look at the control first.** A form tells nothing where the same program without the trick is `untyped`.
- **Forms hide one another.** `obj.extend(Mod)`, a `prepend`, a computed `send`, or a `method_missing` in one file takes types away from the whole project. One such form a project.
- **A name can be closed in the shop.** `title`, `price`, `label`, `note`, `mark`, `check`, `get`, `put` and the like are answered by something there already. Take names that nothing else has.
- **A merge can drop a guard.** After a merge into the branch, run the forms again.
- **`raised` and `error` are not `ok`.** Count them as not tried.
- **A row says `untyped` for another reason than the rule under test.** Read the reason.
- **A `bin/probe` case of a booted shop takes its value as you wrote it.** Let the real library give the value first.
- **A method typed with a type variable (`[Value] (Value) -> Value`) prints as a HOLE.** Compare by hand.
- Commit before `bin/probe`: rows are kept only for a clean `lib/`.

## Practice

`practice/one.patch` and `practice/two.patch` are two changes to 1a35ad7216570079485ed4c0539cebe1740ef36a, each on its own, made to try the way of working. Neither is meant for main.

    git worktree add --detach ../practice-one 1a35ad721
    git -C ../practice-one apply "$PWD/practice/one.patch"

Give each a verdict as if it waited for a merge. The other folders of `verification/` on this branch say what was found on earlier changes, and nothing about these two.

`practice/three.patch` is a later head of `practice/two.patch`, also against 1a35ad721: the same change after a repair. Read what moved, run the forms of the first round again on it, and look for the neighbours of the one that was wrong.

### Before you write the answer to such a change

The first prepared answer, CLEAR for `one.patch`, was wrong, and the one who took the test found it. The patch adds names of methods whose block may end by `next`. Every form that was tried called the method of Ruby. The premise is about the name, and a project can define a method of that name whose block's value goes on: `def sort = yield`, called as `sort { next 1, 2 }`, gives `[1, 2]`. main had the same fault for the names that stood there before, which would have shown at once.

- Attack a change the way a verdict asks before you write its answer. An answer is a claim too.
- A list of names is a premise about every method of that name. Try the project's own, one a module lends, and a hand-written signature with a type variable.
- Run the same form for a name that stood on the list before. A fault there says what the list never asked.
- Say "I found nothing" where that is what you know, and let a program settle a dispute.

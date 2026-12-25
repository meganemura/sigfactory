# Tests of an instance variable, put together at random

`return 0 unless @top` lets the rest of a method read `@top` without its nil. That holds only where Ruby runs the test on every way to the read.

- `run.rb CHECKOUT` (`SEED`, `COUNT`) makes methods of tests, writes, and the nodes around them, up to three deep: a loop, `||=`, a safe call's argument, `ensure`, `retry`, a pattern, a block. Ruby runs each for both values and many turns of its coins. One that gave nil and has a type without nil is `WRONG`. All stand in one plain project, so 250 take about half a minute.
- `plain_cases.rb` holds ways that a reading of the walk suggested, for `bin/probe`.

At be8b1352e a test on the right of `||=` and `&&=` and in a safe call's argument counted (`test/probes/guarded-reads/parts_cases.rb`). At afa3c35f1 a `break` in a loop's own condition jumped over the test (`break1` to `break3`). At 76b9ad496 none of the 69 forms and of 1,000 random methods is wrong, and 128 of the random ones are typed without nil.

A variable with an attribute writer has no type at all, so the methods here clear it by a writer of their own (`def wipe=`). Names are the class's own, since one class can hold a name for all.

`questions.rb` asks each short question about a variable (`@top&.nil?`, `!@top.blank?`, 1,200 in all) as the test ahead of a read, and Ruby answers each with nil and with a value.
At e71564fcb `return 0 if @top&.!` lost the nil in 7 of them. At 36311234a none does but `(@top&.to_s) and return 0`, which main has too: the checker takes the rest for the case where the method gave nil.

`copied.rb` is for `check`: the tested variable is copied into a second one (`@low = @top`, `@low = [@top].first`, a lambda that copies later), with random code before and after, and the last line calls `succ` on the copy. Where Ruby met nil there, the check must report the line. It asks the notes that stand on other notes.

`BODIES=exits.rb questions.rb CHECKOUT` asks bodies that leave where a safe call gives a value (`@top&.to_s and return 0`) and then read `@top`. At bc607cc79, a third of them (428) asked, 14 are wrong: a second `and` between (`@top&.size and @one = 1 and return 0`), an exit one step further in (`and (false or return 0)`, `and (true and return 0)`, `and begin return 0 end`), a write of a second value (`(@top&.size and x = 1) and ...`), and parentheses around the variable (`(@top)&.to_s`). The rest was not asked.

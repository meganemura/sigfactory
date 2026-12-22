# A test that speaks of a reader

Forms for a rule that leaves out a finding on `hat.name` where a test before it, such as `hat&.name` or `fixed?`, shows that `hat` is not nil.

- `ruby_forms.rb`: 17 defs of an Active Record model where such a test comes first and the read is nil all the same, 3 controls, and what `c?` says for a column.
- `other_owner.rb`: the test's method runs on another object, through `delegate_missing_to` or `method_missing`.
- `checker/`: how far a bare test of a pure reader reaches in Steep and scarp (`lib/a.rb`), and the same where the reader is written in front of the test, `hat && hat&.name` (`lib/b.rb`). Both checkers follow `rescue`, `ensure`, a branch, a loop, a lambda, and a block for the second form, and refuse each read that the test does not guard. Neither ends the test in a block that runs later or on another object (`lib/a.rb`, lines 7 and 34).
- `changed_reads_forms.rb`: which changes of the record `ChangedReads` names. It names no change after a block that is kept, and no call on the reader's own value.
- `built_forms.rb`: 48 forms for the built rule, in a copy of `test/fixture/shop`. It writes one model a form, runs each, and holds `sigfactory check` before and after the rule against what the run gave. `LOST` is a read that is nil at run time and whose refusal the rule took away.
- `second_forms.rb`: 93 more, run by `built_forms.rb` with `SECOND=1`. `NEW` is a finding on a read that works and that the check did not name before the rule. The forms named `harmless` hand the record to a method that leaves the reader with a value. The last 12 write a value that is nil without saying so in the text, once behind a test the checker follows and once behind one it does not.

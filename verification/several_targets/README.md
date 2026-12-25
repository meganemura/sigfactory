# One statement that writes several names

`cases.rb` has 87 plain forms: ways a block takes one value apart, ways a multiple assignment stores a list that another method changes, ways another name reaches such a list, and a local that the checkers read wrongly and that a target on another line stores. Run it with bin/probe.

Read at 92f22510b (the head that holds each target as a write of its own) and at main 115f99a47:

| | wrong | right | untyped |
|---|---|---|---|
| main, scarp | 7 | 48 | 32 |
| 92f22510b, scarp | 2 | 43 | 42 |
| 92f22510b, Steep | 2 | 40 | 45 |

Both that are left are wrong on main too: a comment between `|` and `(k)`, and one inside the parentheses. The text that decides whether a file is read at all (`MisreadForms::MAY`) allows only spaces before the parenthesis and no comma behind it.

## The targets as a list of writes

`whole_cases.rb` has 530 forms built from parts: how the value is written, what the targets are, and where the result is read. Read at 9dde058af: 0 wrong with scarp, 0 of the 265 run with Steep. Main 115f99a47 is wrong in 14 of those 265. `cases.rb` stays at 2 wrong, the two comments above.

# Lines written by hand that leave out a nil

`sigfactory check` names a type under `sig/` that leaves out a nil which the code gives. These forms ask whether it names a right line, and whether the hints it reads change another finding.

- `run.rb` makes a small plain project for each form of `forms.rb` and prints what the command says: `CHECKER=steep ONLY=control bundle exec ruby -W0 run.rb CHECKOUT [CHECKOUT...]`. `COMMANDS="assumed --json"` asks another command.
- `shop.rb` boots the shop once and reaches a required `belongs_to` in 16 ways, with `--frozen`, with a path, and with the shelf.

Asked of commit 1d8e78c5b on Ruby 3.4.10. scarp and Steep say the same for the small projects.

| Form | What `check` does |
|---|---|
| `own_severity`, `strict_steepfile` | A Steepfile that makes `IncompatibleAssignment` an error loses findings that the base prints; with the first the exit status goes from 1 to 0 |
| `required_by_the_line` | Names the wrong parameter: the line asks for `a`, so its default `nil` is never used |
| `keyword_and_another_class` | Names the line of another class that has a method and a keyword of the same names |
| `rooted_name` | Names `Shop::Desk` for a nil in `class ::Desk` |
| `or_raise`, `raise_unless`, `default_after` | Names a right line: the same or the next statement keeps the nil out |
| `shop.rb`, with the shelf and a path | Prints a finding that is on the shelf, with exit status 1 |
| `shop.rb`, `by_local`, `chosen`, `in_parens`, `in_begin`, `several`, `chained`, `tapped`, `reloaded` | Names the nil of a required `belongs_to`, which the direct call leaves out |

The other forms are as they should be. `assumed` counted no place as agreeing whose value had no type (`assumed_places`).

Asked again of ad43da910: every row of the table is closed, and `guard_of_another` and `parameters_in_order` are right. Two things were left in what `assumed` says of defaults (`assumed_alone`), which 1d8e78c5b listed as lines that no value reaches:

- A list or a hash that is written out counts as agreeing, also where it holds a value with no type: `sizes = [JSON.parse(text)]`.
- Two calls of one name on one line share what the last one gives, so `one = Tray.new.size, two = Desk.new.size` takes the untyped one for typed.

Asked again of 41111ea16, where only `assumed` changed: both are closed, also one step deeper (`assumed_deeper`: nested lists, splats, keys, constants).

Asked again of 4e02d65ff, which keeps the hints out of the passes that read a file again: in the ten forms `again_…`, with scarp and Steep, `check` says what main (998f0ac0f) says and `MissedNil` once beside it. Nothing is lost and nothing is doubled.

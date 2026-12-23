# Types of the values that a block is handed, and `[T] (T) -> T`

`cases.rb` holds one def with a hand-written signature and one caller per row. In an empty folder, `SIGFACTORY=<checkout> ruby <this folder>/go.rb` prints the type Steep gives the caller, the value that Ruby gives, and what else Steep says.
The rows where the type does not hold the value: a list that changes between two yields or after the yield, and one yielded object that answers `to_ary` in front of `|a, b|`, `|a,|`, or `|a, *b|`.

`SIGFACTORY=<checkout> ruby hand_forms.rb` prints the block type that sigfactory writes for one def, one plain project a form, beside what Ruby hands the block. At commit 23aac9ff02a88763175d22886b27fbef77585509, wrong with both checkers: `self by exec` and `self in class new` (the word `self` for another object), and `lone struct` (a member `to_ary`). `extended` is no wrong type: the extend stands in the run, not in the text.

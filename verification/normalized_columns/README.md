# What `normalizes` leaves in a column

The rule reads the block handed to `normalizes`: where every call in it gives a String, the column keeps its type, else it is untyped.

The files are groups for `verification/constant_elements/shop_groups.rb`, on an app with the table `zslots` of `verification/times_beside_times/README.md`. `forms.rb` has 34 models with a block each and nine shops with code elsewhere; `elsewhere.rb` has 13 shops more, with a method of String that Rails does not call while it boots; `beside.rb` puts a plain body beside the column.

At eeeb6e068, right blocks keep the type (`right*`, `a_shadow`, `no_block_two`). The type is wrong, an Integer or an Enumerator where it says `::String | nil`, in these:

1. A block or an argument of the chain leaves the block early: `return`, `break`, or `next` in it (`a_return_in_a_block`, `a_break_in_a_block`, `a_return_in_an_argument`, `a_next_in_an_argument`, `a_next_in_a_proc`, `a_return_in_a_kept_block`, `a_format`).
2. `gsub` with no replacement gives an Enumerator: `gsub(/a/, &nil)` and `gsub(*[/a/], **{})` (`no_block`, `a_splat`).
3. The block that is read is not the one that runs: a method's Proc whose line holds one other block, a lambda with a `call` of its own, a `class_eval` that gives the file and another line (`a_method_with_one_block`, `called_otherwise`, `evaled`).
4. The method of String is another one: a refinement that the file uses, `String.define_method` or `String.prepend` that runs after the boot (`a refinement`, `String opened late`, `a module in String late`). In the last two, a plain body `"a".swapcase` in the same app is untyped.

A class opened at the boot, a second `normalizes` in the model or below it, one that runs late, `enum`, and `serialize` all take the type away.

At 28838ed5a the forms of `beside.rb` and `elsewhere.rb` that were wrong have no type. `library.rb` has 17 more: a module of String's by a send, in Comparable, or with its methods made in a loop, an alias, a string that is run, a `normalizes` of the app's own, one in a condition. Two kinds are left there, both with code that replaces a part of Rails: `titleize` of ActiveSupport::Inflector written again, at the boot or late, and `cast` of the type that `normalizes` makes. They are wrong before the rule too, which gave every column with a `normalizes` its type.

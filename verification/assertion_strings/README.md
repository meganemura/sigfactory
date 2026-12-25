# Strings that an assertion runs

`assert_difference`, `assert_no_difference`, `assert_changes`, and `assert_no_changes` run a string in the frame of the block they are given, so the string may write a local there, change what a local holds, or write a variable of self.

`forms.rb` holds 21 ways to hand such a string on or to write in it, each a shop of its own for `verification/constant_elements/shop_groups.rb`.

At fda096c2e five are wrong:

- the assertion called by `send`, by a method object, and under an alias: the guard asks for the name of the call;
- `assert_difference("x << 'q'; 0", 0) { }` changes a list, and `assert_difference("@z = 'q'; 0", 0) { }` writes a variable: the guard asks for writes of locals alone.

`texts.rb` asks the guard itself of 37 texts, 10 seconds. At 2a399bca2 the calls by another name are held. Left: a computed name whose string stands in a local or a constant, and a string that changes a list or writes a variable of self.

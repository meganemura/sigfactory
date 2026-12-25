# Strings that an assertion runs

`assert_difference`, `assert_no_difference`, `assert_changes`, and `assert_no_changes` run a string in the frame of the block they are given, so the string may write a local there.

`forms.rb` holds 21 ways to hand such a string on, each a shop of its own for `verification/constant_elements/shop_groups.rb`.

At fda096c2e three are wrong: the assertion called by `send`, by a method object, and under an alias. The guard asks for the name of the call.

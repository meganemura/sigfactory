# A list beside a local that `||=` writes

`x = @l; x ||= "s"`: Steep and scarp say that x is a String after it, and x still holds the list. So a String may go into the list by a way that the checker does not see, and a rule keeps the element type of `@l` only where no such way is left.

- `plain_cases.rb`: 71 forms. The branch on x fills the list by its own name (`a`), the checker takes a branch for one that always leaves (`b`), x goes out of the def (`c`), or the list comes from a call (`d`). Seven of the eight controls keep Integer, `c0` does not.
- `block_defs_cases.rb`: 65 forms. A def in a block of another class reaches the variable by a name put together at run time. The forms with `f` stand beside controls that keep Integer. The controls `e0` do not.
- `random_cases.rb` (SEED, COUNT): the value goes from name to name at random, and each name may take the String.

At 72890c1b3 none is wrong: 71 forms, 65 forms, and 120 random ones, of which 72 end with a String in the list. 7 of the other 48 keep their type.

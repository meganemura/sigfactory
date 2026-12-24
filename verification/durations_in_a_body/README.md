# A length of time in a class body

The rule: a sum with a length of time in a statement of a class body holds the lines around the sum, and no longer the whole body, where the statement writes no local and its blocks take no value.

`shop_cases.rb` holds 39 forms for `bin/probe`, in blocks of `setup` and in calls of class methods. Two were wrong:

- `@days << Date.today + 1.hour`, and `@day = @days.last` as a statement of its own after it: the list carries the value to another statement. This is new with the rule.
- `@day, @n =` with the sum on the next line: a multiple assignment is no carrier. This is wrong without the rule too.

Conditions for the rule: a statement that hands the sum to a method of an object that stays, as an instance variable or what a reader gives, holds the whole body, and a multiple assignment is a write.

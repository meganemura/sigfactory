# A method that gives back what its block gives

`def with_lock = lock { yield }` is written `[Given] () { () -> Given } -> Given`.
The type is true where every way out of the def gives the very value of the block, or nil with `Given?`.
A caller then has the type that the checker gives its own block, so the block has to give what the checker says.

## Conditions

1. The value of the `yield` leaves the def as it is, by itself or in one local that nothing else writes or reads.
2. Each method around the `yield` gives back what its block gives. The checker answers this from signatures, so it is as true as they are.
3. No other body answers the name: no override, no replaced def, no replaced library method around the `yield`.
4. No caller's block ends early with `next` or `break`, and none is handed as a value, since the checkers read neither.

## Files

- `plain_cases.rb`: conditions 1 to 3. The expression says "same", or what the block gave beside what the caller got. `bin/probe` says "ok" for `Given` whatever the answer is, so read the two together. A "HOLE" row with another type than `Given` is about the text that the expression gives.
- `caller_cases.rb`: condition 4, and what stands on such a method.
- `rails_shop_cases.rb`: 47 methods of Rails and of the standard library around the `yield`, in one booted shop.

## Answers

- No form gives a value that the written type does not hold through the rule itself. `Given?` stands where a branch, a rescue, or a rollback gives nil.
- In Rails, `transaction` gives `Given?`, which a rollback needs. `unscoped`, `then`, `Timeout.timeout`, and `Dir.mktmpdir` give `Given`, and they give back the block's value. The others have no type there.
- Two signatures of the standard library do not hold, so condition 2 fails for them: `PStore#transaction` gives nil after `abort` or `commit`, and `Ractor.store_if_absent` gives the value of the first block that ran for the key. A method that ends with such a call has a wrong type without this rule too.
- No type of another method stands on such a method, since the rule comes after all others. An alias, a delegator, and a `send` of such a method stay `untyped`, so a `next` there says nothing wrong.

# Arguments wider than what a query takes

`calls.rb` and `hashes.rb` hold ordinary calls that the check refuses though they run.
`wide_calls.rb` asks a checkout about the rule that lets such an argument pass: 108 calls that run, and 55 that raise.
Each call runs on the shop's tables, so no verdict rests on reading alone.

## The rule at d75fcde32

| | main 89a7d7637 | with the rule |
| --- | --- | --- |
| calls that run and are refused | 72 | 20 |
| calls that raise and are reported | 48 | 16 |

No call that main leaves alone is refused with the rule.

### Calls that run and are still refused

One cause holds 14 of the 20: the rule takes every write of a local in the def or the class, in any order.
`attributes = { name: text }` in one block and `attributes = { sku: text }` in another count for both calls, and the report then names a key that this call never gets.
The tests of a class written in blocks share their usual names (`attributes`, `params`, `status`), so this is the common form.

The condition: a write counts only if its value can reach the call.

- It stands before the call, or a loop or a block that may run again is around both.
- No later write of the local stands between them as a statement of the same list, or of a list around the call.
- It is not in another branch than the call, and not in a branch that ends in `return`, `raise`, `next`, or `break`.
- A local first written in a block is another local than one of the same name in a block beside it.

Where the value written reads the local itself (`status = status.downcase`), the names before it are what the call on it was given, not what it gives.

The others:

- a call with a block, `Customer.create!(given) { |made| ... }`: the diagnostic comes with no call, so the rule never sees it
- a key with a dot in a local, `filters = { "customers.name": text }`, which the rule already lets pass for a direction
- a class that is one of two models, `order(:status, column => :desc)`, and four that the checker refuses for another reason

### Calls that raise and are no longer reported

The text shows the wrong name in most of the 32. Three conditions bring them back without a new refusal of a call that runs:

- A value comes through every expression that hands one on: also `case`, `begin`, `rescue`, `&&`, `||=`, `a = b = {...}`, `a, b = {...}, 1`, and the parameter of a block that `each` or `map` of a list literal gives its elements.
- A call that changes a Hash takes away or adds only what it names. `delete(:extra)`, `except(:extra)`, `slice(:name)`, `compact!`, and `transform_values` leave the other keys shown, and `update`, `store`, `merge!`, and `attributes[:key] ||= text` add theirs. Now one `delete` hides every key of the literal.
- Where the text shows every key of the Hash, each member of its value type comes from one of these keys. A member that none of them takes is wrong: `{ customer: Coupon.new, total: 3 }`.

A key passes when any class of the app has a writer of its name (`quantity_text=` of a line item, given to a customer). The facts know which modules a class has.

## The reach of a write, at fd81afe2b

Calls that run and are refused: 72 on main, 7 there. Calls that raise and are reported: 48 and 45. `CASES=reach_calls.rb` has 65 more that run (61 refused on main, 24 there) and 10 that raise, where a value is written in another place than it is read:

- A read in a lambda or a kept block sees the writes that stand after it in the text (5). For such a read, every write and change of the local in the def counts.
- The same Hash changes under another name (8): `other = attributes`, `trim(attributes)`, `attributes.tap { |all| all.delete(:sku) }`, `[attributes].each`, an instance variable, `merge!({}).delete(:sku)`, `public_send`. Once the value goes anywhere but into a listed read, its keys are not shown.
- `for attributes in rows`, `attributes &&= …`, a delete in the arguments of the same call (3), and a list that a call shortens (1).
- `retry`, `throw`, `next`, and `break` (4) stay: another path brings the wrong keys there.

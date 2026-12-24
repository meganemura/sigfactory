# The result of a method that changes a list

A method that puts a value in a list keeps its result type where no element decides that type: each way out is a literal, a constant, or a call whose declared overloads give one type (`lib/sigfactory/ends/called_ends.rb`).
`plain_cases.rb` holds 169 forms, and `shop_cases.rb` 40 forms with records, dates, and requests.
In each form a second name of the list gets a value of another class before the way out.

The rule ran on e19b696ad.
Five forms got a type that Ruby does not hold, all by one cause:

| Call, with a nil among the elements | Type | Ruby |
| --- | --- | --- |
| `[3, 1].max(rows.last)`, `.min(rows.last)` | `::Array[untyped]` | 3, 1 |
| `Order.first(rows.last)`, `.take(rows.last)`, a relation's `first(rows.last)` | `::Array[untyped]` | a record or nil |

The rule picks the overloads by the shape of the call, one argument.
These methods take a nil as no argument at all, so Ruby runs the overload with none.
A right rule also asks the overload without that argument, wherever no literal shows the argument, and types the call only where both give the same type.

`verification/nil_arguments` has the same cause for a call that the checker refuses.

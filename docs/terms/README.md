# Terms

[日本語](README.ja.md)

The words that sigfactory's documents and reports use, each with one meaning.
The examples are from the invented shop.

"Mistake" and "wrong" alone do not say whose mistake it is. Say **fault** for the application's code and **wrong type** for a type.

## Code and findings

| Term | Japanese | Meaning | Example |
| --- | --- | --- | --- |
| Fault | バグ | A mistake in the application's code | `customer.nmae` for `customer.name` |
| Wrong type | 型の誤り | A type that a real value does not fit, whoever wrote it | `Integer` where a String comes |
| Finding | 指摘 | One thing that `sigfactory check` reports, right or not. The command's own output says "diagnostic" | "`Customer` has no method `nmae`" |
| Real finding | 正当な指摘 | A finding that names a fault, or a gap in what the application states | `nmae` exists nowhere |
| False finding | 誤報 | A finding against code that is right | "may be nil" where the code has just ruled nil out |
| Missed fault | 見逃し | A fault that gets no finding | `nmae` is called and `check` says nothing |

## The three levels of a finding

A person decides whether a finding is real or false. A level is what sigfactory can say before that: how far to trust the finding.
`check` prints the last two ([likely and needs review](../commands/README.md#likely-and-needs-review)). It does not print a finding as confirmed yet.

| Term | Japanese | Meaning |
| --- | --- | --- |
| Confirmed | 確実 | The code or the booted application shows that the finding is real |
| Likely | ほぼ確実 | Nothing shows it for this finding, but no finding of its kind was false in the applications that were graded |
| Needs review | 要確認 | sigfactory cannot tell whether the finding is real or false, so a person decides |

## The three central numbers

[Metrics](../metrics.md#the-three-central-numbers) defines them. Higher is better for each.

| Term | Japanese | What it asks |
| --- | --- | --- |
| Coverage | 型付け率 | Of all the values in the code, how many have a type? |
| Truth | 型の正確率 | Of the types that a run of the application's tests could settle, how many held? |
| Recall | バグ検出率 | Of the faults planted in a copy of the application, how many got a finding? |

## What a type stands on

[Goals](../goals.md#derived-types-and-promised-types) has the full definitions.

| Term | Japanese | Meaning | Example |
| --- | --- | --- | --- |
| Derived type | 導出した型 | A type that sigfactory works out from the code, the booted application, and the contracts | `Integer` for a method that returns `orders.count` |
| Promised type | 宣言した型 | A type that an agent or a person writes in the application's own signature files. It stands on the word of its writer | `String` for a gift message that arrives as JSON |
| Contract | 契約 | The type of a library's method that sigfactory ships, with what it stands on | `Order.find(1)` gives an `Order` |
| Premise | 前提 | What somebody has to believe for a type to be right | "No gem replaces this reader of Rails" |

"Proved" (証明した) is kept for what Lean proves. A derived type is not a proved one.

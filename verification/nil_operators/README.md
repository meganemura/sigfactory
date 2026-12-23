# When an operator on a value that may be nil has the other class's type

A line on NilClass says that `+` or `>` raises on nil, so the checker leaves nil's part out. The line is false for one reader: a signature that asks for an interface with that operator takes nil for such an object, and its overload for nil is never reached.
Ruby's own methods lose nothing by it, as the rule says for each interface. A signature of the app or of a gem may name the same interface, by its name, in an interface that includes it, by an alias, or as a bound of a type parameter. So an interface is let through only where Ruby's own signatures alone name it.

- `shop_cases.rb`: five signatures of the app and three controls, for bin/probe.
- `plain_cases.rb`: operators in loops, rescues, writes, blocks, and on lists, records, texts, and matches. None gave a wrong type.

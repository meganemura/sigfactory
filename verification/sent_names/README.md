# Names that a send or a macro takes from its callers

`Redefined.macro_calls` lists every call of a def, so that a macro that defines by a string takes the names those calls pass.

- `macro_cases.rb` reaches such a def by calls the table does not count: `Pic[name] ||= 1`, `Pic.made ||= name`, a target of a multiple assignment or a `for`, `case name when Pic`, `[Pic].include?(name)`, `method_missing`, `const_missing`, and `inject(name)`. On main 710a0b53 these 9 give a wrong type with both checkers, and 5 cases do not.
- `paper_rule.rb` asks the same of a rule that is not built, for `public_send(name, value)` in a def whose calls all pass a symbol.

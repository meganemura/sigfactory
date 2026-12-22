# Names that a send or a macro takes from its callers

`Redefined.macro_calls` lists every call of a def, so that a macro that defines by a string takes the names those calls pass.

- `macro_cases.rb` reaches such a def by calls the table does not count: `Pic[name] ||= 1`, `Pic.made ||= name`, a target of a multiple assignment or a `for`, `case name when Pic`, `[Pic].include?(name)`, `method_missing`, `const_missing`, and `inject(name)`. On main 710a0b53 these 9 give a wrong type with both checkers, and 5 cases do not.
- `paper_rule.rb` asks the same of a rule that is not built, for `public_send(name, value)` in a def whose calls all pass a symbol.
- `given_shop_cases.rb` asks what each reader makes of the name a settled send gives. Each class of a booted shop sends one name that changes what `title` answers, 20 of them beside three controls. `LITERAL=1` writes the send by hand in place of the parameter. Run one class at a time with `ONLY=name`, since one that does not settle hides the others.
- `late_shop_cases.rb` holds such calls with nothing else near them, with and without a send. On main 74275789, 8 of 12 give a wrong type with both checkers: `define_singleton_method`, `class_attribute`, `delegate`, and `redefine_method` by a literal send, `redefine_method` called plainly, `try(:attr_reader, :title)`, and a `require` of a literal path, plain and sent. The plain calls of the first three are read.
- `view_shop_cases.rb` and `view_parameter_shop_cases.rb` call a private method of a helper from a partial that no text renders by its name, so its Ruby is not read. The first needs a send that settles. The second gives a wrong type on main: the parameter takes the values the Ruby files pass.

```bash
SHOP_ROOT=$PWD/test/fixture/shop ONLY=delegate bundle exec bin/probe verification/sent_names/given_shop_cases.rb
```

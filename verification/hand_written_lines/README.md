# A signature line written by hand for one method of a module

The question: a person writes `module Stamped; def seal: () -> String; end`. Which types of the module's other methods may stand?

- `pure.rb` asks `Overrides#anywhere` about 60 texts that give the method another body.
- `cases.rb` holds 40 small projects for `bin/probe`. `SPREAD=loose` and `SPREAD=any` add a class that may be of any kind.
- `holders_cases.rb` holds 41 ways to give the module to one more object. `LINE=0` leaves the line out.
- `shop.rb` runs one form in a booted copy of the Shop app (`SHOP` names the copy), with one or more checkouts.

Result of 2026-12-25 for 881fdd9e7 against 644293bb9: with the line, the change writes what the base writes with no line.
Types that Ruby refutes, and that the base writes too with no line:

- an initializer mixes the module into a class of Ruby's own (`Set.include(Stamped)`) that answers a name with another type (`shop.rb ruby_class`);
- a plain project gives the module by `prepend`, or by `class_eval` of a text (`holders_cases.rb prepend`, `eval_text`);
- `enum` in a model defines a predicate that the module has too (`shop.rb enum_over`, seen with the line).

Where another text replaces the very def that the line speaks of (`Stamped.class_eval { def seal = nil }`), the line itself is false, and the types that follow it are too. The base does the same.

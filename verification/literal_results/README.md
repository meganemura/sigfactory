# A method whose every exit is a literal, written as the union of them

The rule under test: `def direction = flag ? :asc : :desc` gets `:asc | :desc` in place of `::Symbol`. The value itself is right by the text. What has to be shown is that no caller becomes wrong or refused by the narrower type.

`callers.rb` runs each caller in Ruby and checks it twice, with the class and with the union, on Steep 2.1.0 and scarp: 135 callers of a symbol, 68 of an integer, 45 of a text, each with either literal as the value, and 12 of a symbol or nil. Both checkers give the same answers.

    CHECKERS="scarp steep" ruby verification/literal_results/callers.rb FOLDER

## What holds

1. **For a symbol or an integer the checker itself says where the union goes wrong.** 63 values get a type that does not hold them, and in 59 the checker reports a line that it does not report with the class: an element pushed to a list, a count in a hash, `n += 1` in a block, another value for an instance variable. So the condition is one question to the checker, and no list of calls: *with the unions written, the report has no line more than with the classes, hints included; else the method goes back to its class.* Lines on a branch that cannot be reached are the exception, since they are true.
2. **The other four are a local that `for` or an `ensure` writes again.** There the checker is silent. sigfactory's reading of locals written more than once (`Reassigned`) names both.
3. **A text stays `::String`.** A frozen literal is not changed, but its copy is: `dup`, `+mode`, `clone(freeze: false)`, `encode`, `force_encoding` return `self` in RBS, so `mode.dup << "x"` still has the literal type and the checker says nothing. 28 of 90 callers are wrong in silence.
4. **A list or a hash that lives on.** `[1].map { direction }` is `::Array[(:asc | :desc)]`. In a result, a parameter, or an instance variable, code that the check does not read may push another symbol to it, which `::Array[::Symbol]` holds. So a literal inside another type there sends the method back to its class. Look for the literal and not for the text of the union: the checkers print `[::Integer, (:asc | :desc | nil)]` and `(:asc | :desc | ::Symbol)` too.
5. **The spelling.** `spellings.rb` asks each literal back from the text RBS writes for it. `:"a\"b"`, `:"a) | (b"` and `:"\#@a"` do not come back, and scarp does not parse `:é`, which takes the whole signature file away. ASCII names (`/\A[A-Za-z_]\w*[?!]?\z/`) and integers do.
6. A union that also has the class (`:asc | :desc | ::Symbol`, a default of a parameter or a second write) is the class, and is written so.

## The built rule

`random_bodies.rb` writes random bodies of a def (branches, `case`, `rescue`, `ensure`, loops, blocks with `return`, `next`, and `break`, and more), asks the rule what each gives, runs the body on every combination of its arguments, and looks for a value that the union does not hold.

    ruby verification/literal_results/random_bodies.rb CHECKOUT [COUNT] [SEED]

Of 140,000 bodies in three seeds the rule gives 19,588 a union, and none gave a value outside it. With a mistake planted in the rule (a `return` in a block is not read), 134 did.

`replaced_cases.rb` has 35 texts where another def answers the name (`prepend`, `extend`, `define_method`, an alias, a class below, a singleton class). Run it with `bin/probe --env SIGFACTORY_LITERAL_RESULTS=1`. One is a hole, and it is not the rule's own: with `module M; def way = :asc; end` and `class Q; extend M; def self.way = :other; end`, no result of `M#way` counts the def in `Q`, whatever type it has.

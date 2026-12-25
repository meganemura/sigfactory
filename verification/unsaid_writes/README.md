# Writes and modules that the text says only in part

`cases.rb` has 48 plain forms: code that the checkers read as untyped and say nothing of (a branch of `case ... in`, the value of `x&.n ||= ...`, a block keyword's default), which writes a variable, hands a value on, returns, breaks, or yields. `mixed_later_cases.rb` has the modules that a class takes while the code runs, and those it names by what an ancestor holds.

Wrong rows, main 115f99a47 against 67a3c61ab:

| | main | 67a3c61ab |
|---|---|---|
| `cases.rb`, scarp | 8 | 5 |
| `cases.rb`, Steep | 6 | 5 |
| `mixed_later_cases.rb`, scarp | 29 | 3 |

What is left, all of it wrong on main too:

- Two writes of one variable on one line, one that the checker says and one that it does not: `@v = 1; case x; in Integer then @v = :s; end`. The writes are compared by path, line, and name.
- A local written in the value of a safe call's `||=`: `y = 1; @point&.n ||= (y = :s); y`.
- `klass.include(Object.const_get("Loud"))`, and a module of the superclass named in a block or on a receiver: `Till.class_eval { include Till::Keeps }`, `Till.include(Till::Keeps)`.

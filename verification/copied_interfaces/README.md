# A copied line that names a generated interface

`run.rb CHECKOUT...` writes signatures for a small plain project, puts a line with the name of a generated interface under `sig/`, and prints what each checkout writes and says then (35 forms, `ONLY=a,b` picks some).

Result of 2026-12-25 for 478a5ae46 against 71ffa5266: no form gained a wrong class type that an interface of the author's own does not give on the base too (`kept_or` and `kept_own`: nil answers `to_i`, and `case @v when nil` is then `::Integer`).
`listed_name` and the `clash_*` forms were wrong there where two sets of methods are spelled alike (a wrong name in `sigfactory untyped`, a false line of `check`); they are right at 9c4151277.
`kept_copy_more`: the interface becomes the type of an instance variable, so `check` refuses other calls on it.

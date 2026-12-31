# Extraction tool probes

Run `ruby test.rb` from `lean_to_ruby`. The example calls a Lean function
named `Not` with 7. Lean prints 6. A bare Ruby call of `not(7)` produced
false. The test compares the compiled result and checks other keyword
spellings on small compiler inputs, including Return and Yield.

Run the isolated architecture check for the two load witnesses. The
compiler must reject both an adjacent pair of string literals spelling
the library name and an absolute literal path to the library entry.
These are checks on the tools themselves, independent of inferred types.

The same example defines Shop.Array and returns an empty List Nat.
Both the Ruby value and its RBS signature must use the runtime Array
even when the generated module has its own Array constructor.

Its Initialize projection must also return 7. Without a separate field
prefix the generated reader replaces the Data constructor.

Run verification/semantics/control_derived.rb with the project bundle
to parse aliases for Bool, Option and other reserved names and reject
two layouts with a common normalized name. The standalone test also
rejects singletonMethodAdded before Ruby invokes it as a definition hook.

Shop.save stores a partially applied binary function. The compiler
must refuse this local application instead of invoking a binary Ruby
lambda with one operand. It also refuses Ruby numbered parameter names.

Run the architecture check for grouped literal requires, including
nested parentheses, a begin expression, addition and interpolation.

Shop.first stores a function returning the second type parameter.
The standalone test checks the result and its nested RBS type variable.

Shop.keep applies a callback with a polymorphic result. Shop.saved
instantiates it at a function type, so the local application must be
rejected before erasure. The architecture check also exercises splats,
unary plus and minus, and freeze against the compiler import list.

Shop.packed instantiates the result variable in a stored function at
another function type. The compiler must refuse the change of arity.
Check autoload and dynamically wrapped requires on both sides of the
compiler boundary with the architecture test.

The standalone example also rejects BEGIN and END for constructors
and module names. The architecture controls cover loader references
through send, Method objects, block forwarding and alias.

Literal splats, wrapped selectors, nested sends and symbol procs can
refer to loaders. In contrast, :load and :require as keys passed to
fetch and [] through send are ordinary data. Check both directions.

A literal path to a protected component is a reference regardless of
the dispatch API. The controls include enum_for, to_enum, folds,
captured dispatch methods and grouped selectors.

Also use the dispatch controls with json from the generated file,
where no loads are allowed. Resolve path components before checking a
reference to the generated file, including verification/./semantics.

Exercise generated calls with single-operand splats, captured dispatch
via symbol procs, nil blocks on folds, aliases and symbol name access.
Keep the ordinary hash and explicit fold-block controls.

Run test/derived_report_test.rb for the cold and warm comparison.
Cart#echo returns its argument. A later rule types it after the rounds.
Both reports must include it with the same decision and refusal.

In test/core_observations_test.rb a file ends its Ruby section with
__END__. A second file overrides Cart#price. The first method alone
matches Integer. The combined input must refuse for both LF and CRLF.

The subclass reopening case in test/core_observations_test.rb checks
two file orders and six parent expressions. A Basket#price returning
a symbol must keep Cart#price from being confirmed as Integer.

The Unicode parent case keeps an unrelated integer result available for
Café, ::Café and Shop::Café in both report modes.

The write witnesses run in `test/core_observations_test.rb` and in the
Lean comparison in `verification/semantics/compare_derived.rb`. After
`@x = 1`, an interpolated string containing `#{@x = :bad}` can leave a
Symbol in the variable. A conversion premise still needs to account for
the assignment. In `@x = (false && 1)`, only the left operand runs.
A translation collecting writes from both operands cannot use the final
operand as the value of the assignment.

Omitting `n` in `def price(n = (@x = :bad)); @x; end` can replace an
Integer with a Symbol. The same applies to keyword parameters, blocks
and lambdas. The four plans in `CompareDerived.default_plans` check that
the written value reaches the union even when a caller can supply `n`.

In `CompareDerived.read_plans`, a custom writer stores a Symbol when
called with an Integer. Treating `self.x = 1; @x` as a direct store then
read incorrectly gave Integer. The control `@x = 1; @x` returns Integer
and the field can still be nil before its first write.

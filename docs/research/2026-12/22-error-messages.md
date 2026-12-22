# What full_messages can promise

A call such as `record.errors.full_messages.join(", ")` needs an Array
receiver. The standard method maps the stored Array. Its elements need
not be strings. Inserting an object whose full_message returns 7 through
the public objects reader gives a mixed result. The candidate signature
therefore returns `::Array[untyped]`.

## Conditions and counterexamples

The library constructs an Array. Its copy! writer accepts an object
whose errors.deep_dup can supply a different collection. Even without
copy!, replacing map on the exposed Array can return 7. Verify also
found that replacing deep_dup on the Array or errors on the source
object bypasses the original writer check when the object is duplicated.
The contract checks the reviewed bodies, visible writes, late definitions
and both sides of the duplication path. It still assumes standard
behavior in code outside the inspected sources. Archive conformance
observes examples and does not prove that open-world premise.

## Local evidence

On the Shop fixture, remove only the deliberate DistinctMessages prepend
in the temporary copy. Run `bundle exec ruby -Itest test/error_messages_test.rb`
and `bundle exec bin/probe --base 4b0f4037 test/probes/error-messages`.
The generated signature changes from untyped to Array on stock Errors and
returns to untyped on replacement. The original Shop fixture retains the
prepend.

Writebook, Ruby 3.4.10, Rails 8.2.0.alpha, test, no collection, body
inference enabled, before the final source-reader guard. Reverting just
the generated full_messages line left Scarp at 2,368 typed calls out of
3,322 in 117 app/lib files in both arms, with no diagnostic changes.
This comparison holds other generated signatures fixed. It does not
measure transitive inference or establish a gain on main. Check direct
join sites separately before deciding whether the extra guards pay off.

Verify compared 2ebd552a with 6b6ce029 on Lobsters 264d589 in a local
SQLite test boot. Scarp read all 139 app/lib files. Typed calls rose from
6,694 to 6,701 of 9,890. Of 15 full_messages sites, 8 returned Arrays and
7 still had unknown receivers. All seven newly typed calls were join.
The 11 affected files retained the same 56 diagnostics. Only the Errors
signature changed. The reported 355 methods, 60 instance variables and
2 parameters were unchanged. This supports the outer Array rule without
assuming string elements. Official target measurement remains separate.

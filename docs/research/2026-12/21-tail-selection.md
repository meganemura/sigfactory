# Isolating map and transaction results

Base d9bd12a6 plus the binding guard from 76ad0140. Verify's c6aaa223
reported six improved body types with these two selectors across two
frozen Rails signature sets. A body change need not become a signature.
Use SIGFACTORY_GENERIC_TAIL=map_transaction to isolate this part of the
experiment. The original value 1 still enables the broad experiment.
Both are off by default. The results key includes the switch value.

The restricted mode requires a plain call with no arguments and a
literal block. In addition to the existing break and next screen,
reject explicit returns, redo, retry and direct throw or catch in
the call. The local is only inserted for checker inference. A normal
check reads the original body. Run bundle exec ruby -Itest
test/generic_tails_test.rb. Ten tests passed with 85 assertions.

A custom map can inspect its block's binding and observe the new
local even when the rewritten method contains no frame inspection.
The runtime counterexample returns false before and true after.
This mode selects candidates only. TailCallee still needs frame
independence and effective dispatch. TransactionResult additionally
needs rollback handling and nullable output. Neither the selector
nor unchanged diagnostics prove these conditions.

## Text-only generation

Use the saved plain gem copies of CodeTriage and Lobsters. They put
application code under lib with a minimal gemspec, a Steepfile and
Sigfactory.types_from_bodies = true. They do not boot Rails or load
the Rails contracts in the historical replay. In separate copies
run sigfactory rbs and sigfactory check --frozen --json --no-baseline
with SIGFACTORY_CHECKER=scarp and SIGFACTORY_GENERIC_TAIL set to 0
or map_transaction. Compare decisions by owner, method and parameter,
and the check output as a byte stream. Regenerate both sides when
the generator changes, since the source digest keys frozen checks.

CodeTriage has one selected site. The emitted UsersHelper result
available_times_of_day goes from Array[untyped] to Array[Time].
It maps a range to UTC times. Across 290 method, 76 parameter and
103 variable decisions only this result changed. Both runs report
28 typed methods, 22 variables and two parameters after three rounds.
The 608 JSON diagnostics were identical. The Slim caller lies outside
the Ruby check, so there is no evidence of editor or call coverage
gain there. The counts do not represent booted Rails or default mode.

Lobsters has six selected transaction and two map sites. All 765
method, 40 parameter and 214 variable types stayed the same, and the
generated signatures match byte for byte after four rounds. The plain
project lacks the Rails transaction declaration. At the six transaction
sites the stored reasons identify two unknown input receivers and four
unknown persistence results (destroy! twice, save! and create!). The
two map receivers depend on untyped tokenize and active results.
Changing call context alone did not resolve these dependencies. The
historical Rails signature replay cannot establish emission on a
freshly booted project. Request that comparison separately.

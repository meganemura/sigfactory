# Temporary writes in Shop

Run from the candidate checkout using its test helper and gem. Set
`replay` to the absolute path of this directory in the evidence checkout.

```sh
out=$(mktemp -d)
SIGFACTORY_CHECKER=scarp READER_MANIFEST_DIR="$out" bundle exec ruby -Itest "$replay/replay.rb"
```

Use a new output directory for each head. Compare the per-case JSON
maps of RBS paths to SHA-256 digests and inspect the printed triples
(case, observed classes, emitted return types). Compare each case with
the same case on the other head. The runner expects the three reader
declarations to exist with one overload each.

Each fixture eagerly loads a fresh Shop, observes the three reads during
the temporary write and checks that the original application and zone
objects are restored. A method that captures public_send can invoke the
writer directly without passing a keyword. Requiring a matching keyword
therefore needs an independent reason to exclude that dispatch path.

This regression checks the current exact singleton contracts or untyped.
An untyped result is a withdrawal, including in the control. Review its
coverage cost separately. A missing declaration or changed contract shape
needs inspection. Passing examples cannot establish complete writer
coverage for arbitrary Ruby.

## A method on one response

Run the same command with `response_pair.rb` in place of `replay.rb`
and a new output directory. The test uses one workspace across four
generations, booting a fresh process for each observation. It compares
two instances of ActionDispatch::Response. Only one receives the
singleton method. A class declaration must account for both instances.

The two overrides should withdraw the return type. Removing them should
restore the control type and all original RBS hashes. Loss of the
control type is reported as a coverage regression. On d582857e both
overrides retained Rack::Headers for a receiver returning Integer.

## Receivers recovered from return values

Select `-n '/from_|control/'` to compare ordinary reads with two
indirect writes. In Shop the superclass of the application class is
Rails::Application, whose module_parent is Rails. Date.today.to_time
returns an instance of Time. In both examples the only explicit Rails
and Time receivers in the fixture call application, zone or current.

On cfae9505 both mutations escape the reader check. Inspecting how a
constant occurs in source cannot by itself exclude other references
to the same object. The two routes depend on Shop's superclass and
the runtime date conversion. Replay them before relying on either.

## Class forwarding to a controller

Select `-n /request_relay/` in response_pair.rb for the second sequence.
It enables body inference in the temporary Shop. The first assignment
goes to an independent class accessor. The second writes directly to the
controller. The next two forward the same assignment via method_missing, first
with a splat and then with one positional argument.
The last restores the independent accessor. Direct and forwarded writes
both make the controller return an Integer. Inspect Metal#request and
BoxesController#read_request together, since withdrawing the library
contract alone could leave a stale caller type.

The two sequences use distinct manifest names. To run only the response
comparison use `-n /single_response_override/`.

On cfae9505 the splat case withdraws both types. In the positional
case the caller is untyped but Metal#request still claims Request.
An untyped caller can mask an incorrect library declaration.

## Time withdrawal across callers

Run the following from the candidate checkout with the replay file from
this evidence branch.

```sh
SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest /path/to/time_withdrawal.rb
```

This tests the December 22 decision to withhold Time.zone and Time.current.
It requires six untyped returns in the Shop skeleton, including two direct
app readers and two callers one step further away. A missing declaration
or a changed overload count requires separate inspection. The test starts
with body inference on, temporarily clears the default through an indirect
call, then restores the source. It compares every emitted file after
restoration and checks runtime zone identity in each process.

On the combined pre-withdrawal tree a847a157, all six slots have types in
the control. Under the indirect write only Time.zone retains a type, even
though the zone is nil. The control failure measures the planned policy
change. The indirect failure demonstrates the incorrect non-null claim.
This test makes no decision about Rails.application.

Set `TIME_PREPEND=1` to also change singleton lookup before restoring
the source. Each scenario boots a separate process against the same
Shop checkout. The prepend lasts until that process exits. On 8031e297
both mutations produce nil and Time at both depths. The indirect call
leaves one incorrect claim (Time.zone). Prepend leaves three (Time.zone,
zone_value and zone_again). The full output tree matches after restore.
The final withdrawal assertion intentionally fails on this revision.

## A module on one response

Run response_pair.rb with RESPONSE_MODULES=1 and -n /single_response/
to check the additional #606 premise separately from #609. Use a fresh
manifest directory. This mode enables body inference and returns the
modified response's headers directly. Each row prints the runtime class
followed by the library and application return types, in that order.

On 8031e297 both a singleton-class prepend and an extend make the call
return an Integer. The library still claims Rack::Headers in both cases.
Only extend withdraws the application type. The strict test is expected
to fail while this limitation remains. The default test still checks
direct definitions and a second unaffected instance.

## Time withdrawal and checker diagnostics

Run from the candidate checkout with the replay file on this branch.

```sh
for engine in scarp steep; do
  SIGFACTORY_CHECKER=$engine bundle exec ruby -Itest /path/to/time_diagnostics.rb
done
```

Set `TIME_BASELINE=1` only to reproduce the pre-withdrawal observations
on 849bb194. The default expects an untyped return and a remaining
diagnostic on the independent string typo. The fixture checks diagnostic
lines in zone_reader.rb only. Keep the four calls on separate lines.

Before and after restoration, name succeeds and to_a raises. After
prepend, name raises and to_a succeeds. Those observations apply to the
path that runs ZoneChange first. On the baseline both checkers flag
to_a and both typos on all three runs. Withdrawing the type should
also lose a useful diagnostic on nmae. Silence on an untyped receiver
does not establish safety.

## Grouped and splatted module constants

From the candidate checkout, run the replay with a new manifest directory.

```sh
READER_MANIFEST_DIR=$(mktemp -d) RESPONSE_MODULES=wrapped SIGFACTORY_CHECKER=scarp \
  bundle exec ruby -Itest /path/to/response_pair.rb -n /single_response/
```

On 269db674, plain prepend and extend withdraw both returns. Grouping
the same constant in parentheses leaves both returns typed. Expanding
a literal array leaves the library return typed. All four changes give
Integer in Ruby. The test checks that restoring the original source
reproduces every generated RBS file before reporting retained claims.

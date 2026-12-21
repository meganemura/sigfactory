# Active Storage reader experiment

## Motivation

In the partial Campfire and Writebook boots, 10 and 5 attachment
accessors respectively lack reader types. A syntactic scan found
48 and 12 calls immediately following a possible attachment read.
These are upper bounds including unrelated methods of the same name.
A generated reader does not itself add a source declaration.

## Isolated proxy experiment

In a copy of Writebook 55b7c89f with the body-enabled macro experiment,
change only the two application has_one_attached results to
ActiveStorage::Attached::One and add a minimal proxy signature.
Run scarp 0.3.3 check --format=json --calls on each copy. These direct
runs read different inputs from the gem's prepared checker directory.
They are not stats measurements.

The baseline has 2389 typed calls of 3322. The direct proxy has 2392
but adds four missing calls across blob, variable? and variant. Reject
this variant. Adding untyped forwarded results raises typed calls to
2396 with no diagnostic delta. The proxy uses delegate_missing_to
with allow_nil. Its caller cannot assume the non-null type of the
attachment's own blob. A call resolving to an untyped result is
distinct from inferring a useful return type.

## Experimental gate

Enable SIGFACTORY_ATTACHMENT_READERS=1. Require the named declaration
on its own model, an effective public reader with no arguments on the
generated association module, and the matching generated source in
the loaded Active Storage gem. Require the ordinary constructor and
look for dispatchers and delegated targets at boot. Let the ordinary
outside-namespace collector describe One. Preserve the writer.

Before the final dispatcher checks, an isolated Rails runner observed
two own readers. Replacing the first on the model removed only the
first from the inventory. Merely starting a process before the models
load can yield an empty inventory.

This is a partial forwarding surface. Other delegated names can still
be missing. Runtime replacement, a write through an alias to the
memoization hash or a shadowed constant can invalidate the proxy
assumption. No proof of cache integrity is claimed. Keep disabled.

## Generated signatures

In the actual Writebook replay, use the partial test boot with body
inference disabled, the experimental switch enabled and no application
signatures or collection. Reflection gathered five rows. Four emitted
readers return ActiveStorage::Attached::One, including two application
readers. The remaining reflection was outside the generated models.
The many-reader control and both application writers stayed untyped.
The collector described the proxy's 13 direct public and private
methods. All three forwarded results stayed untyped. In particular,
the actual writer does not assign the synthetic control's bool
result to attached?. The focused Shop test passed 20 assertions.
These generated readers do not increase the explicit def denominator.

## Memoization and the off transition

A generated method returning the contents of a memo table is only as
reliable as the table. A record method could run the following code
before the reader. The generated method still has the same owner,
arity and location.

```ruby
@active_storage_attached ||= {}
@active_storage_attached[:receipt] = 1
```

Withdraw the experiment across the inventory for direct references,
literal accessor names, escaped names, possible reflective writes or
parse errors. Include initializers in the scan. Reuse the existing
non-record exception for a reflective write on self. Remove the
expansion only for this checked run. Changing the flag in either
direction now refreshes reflection so that an outside proxy class
collected solely for the experiment does not persist after disabling it.
This is not a proof against external mutation or dynamic evaluation.

The new checked-input filter retained 5 of 5 boot observations on
Writebook's 117 checked Ruby files plus initializers. Before that
filter, 8b9db8b5 with the switch on produced 2352/3322 typed calls,
951 untyped calls and 19 error calls. The saved default replay
produced 2345, 958 and 19 respectively. Both reported 6/544 typed
explicit method results. Do not count the seven resolved calls as
seven new source declarations.

The matched 8b9db8b5 off replay after enabling the experiment
reproduced the saved default counts. It retained a skeleton for One,
so equality of counts here does not imply equality of boot facts.

## Computed reads and conflicting observations

A computed read can leak an alias even without a reflective write.

```ruby
record.instance_variable_get(key)[:receipt] = 1
```

Withdraw the reader for dynamic keys and reflective method references.
A literal unrelated key remains eligible. Also require exactly one
row per model and accessor before comparing its definition. Otherwise
a competing definition could be filtered away before counting rows.
These checks do not cover arbitrary dynamically constructed sends.

For the matched 8b9db8b5 pair, frozen check without a baseline
reported 16 errors and five warnings on both sides, with no changes
by path, line, column, diagnostic ID and severity. No files were
reported as NotChecked. These are raw diagnostics. No independent
false finding classification was performed.

## Forwarded calls in Campfire

Local partial boot 8a58768a with 9398a1c4, body inference disabled,
produced eight One readers. Frozen stats gave 3279/5254 typed calls,
1924 untyped and 51 errors. The saved default had 3269, 1951 and 34.
There were 17 missing methods on One across nine names. The explicit
return count stayed at 27/888. Reject promotion with this regression.

Observe the public parameter shapes on Attachment or Blob after
generating attribute methods. Refuse shadowing at each prior receiver.
In a Rails runner using the actual One and Attachment classes with
substituted links and a terminal block echo, proxy.open passed the
block to Blob despite private Kernel#open on both intermediate classes.
An explicit receiver invokes method_missing in this case. Exempt only
the inherited private Kernel implementation for open. Require the
observed optional tmpdir keyword and block. Keep all forwarded results
untyped because delegation can return nil. A replacement method_missing
on the same owner, another target at runtime or a post-boot monkey patch
can invalidate the assumptions. This remains experimental.

## Evidence validation and matched replay

The first CLI boot at a53c7dd7 exposed a missing validator for the
method field. Both Reflect and Facts must accept the same rows.
a8f6c1b1 restricts the selector spelling and accepts only zero, one
and open shapes. The boot still checks the reflected arity and
visibility evidence. Four focused tests passed 76 assertions and
the Facts expansion key parity test passed.

On Campfire 8a58768a with types_from_bodies disabled, the matched
9398a1c4 off run reproduced 3269 typed, 1951 untyped and 34 error
calls out of 5254. Switching on gave 17 new Ruby::NoMethod diagnostics
on One with no other location or ID change. Both sides included one
NotChecked. These counts cannot establish the number of false findings.

With a8f6c1b1 the CLI generated all nine previously missing names.
Only active_storage/attached/one.rbs changed relative to 9398a1c4 on.

Frozen Scarp stats on a8f6c1b1 report 3296 typed, 1924 untyped and
34 error calls in the same 5254 calls and 190 files. This recovers
17 calls from the first implementation, giving 27 additional resolved
calls over the off baseline (62.22% to 62.73%). Explicit return
coverage remained 27/888. Equal error counts alone cannot establish
equal findings. Keep the experiment disabled.

The frozen check without baseline also completed on both sides.
There were 36 errors and 28 warnings each, including the same one
NotChecked. The multiset of location, diagnostic ID and severity
did not change. The only message text difference was the numerical
type variable in one BlockTypeMismatch. All 17 new missing method
reports from the earlier experiment disappeared. This comparison
does not classify the remaining diagnostics as true or false.

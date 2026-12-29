# Testing changes at view reads

This is a conditional Campfire experiment. None of these signatures should
be installed. Use the [review notes](REVIEW.md) for renderer premises.

## Product rerun

Moving the disposable copy's results.json aside is necessary. A first run
reused the baseline, which was byte-identical and was discarded. A fresh
25-round run with the single selected render reclassified left the same
3,452 slots, with 1,131 untyped instead of 1,142. The only changed file
was sig/sigfactory/_views.rbs. All eleven additions were instance variables.
Of 51 slots sharing the old reason, 14 reached another untyped value and
26 still had a possible module write, including 24 that might be read
before assignment. The CLI's narrower summary did not change.

## Caller comparison

Run sigfactory templates in another fresh copy with the original signatures
and retain the compiled texts privately. Of the templates, 111 compiled
and six were unread. view_calls.rb finds 18 reads of the eleven fields
in 14 templates. It writes copies of the compiled Ruby for static checking
only. One edit calls to_s on each read. The other calls an absent method.
Neither input is executed. The control tests method availability only.
Changing the result of a containing expression can itself change behavior.

~~~sh
v=sigfactory/_views.rbs
ruby "$d/view_calls.rb" "$base/$v" "$trial/$v" "$compiled" viewprobe
ruby "$d/view_subset.rb" "$base" "$trial" subset
ruby "$d/view_subset.rb" "$base" "$trial" with_arrays --containers
ruby "$d/mail.rb" "$source" "$base" "$trial" subset viewprobe/sites.json mail
ruby "$d/mail.rb" "$source" "$base" "$trial" with_arrays viewprobe/sites.json fullmail
~~~

Use the same offline scarp invocation as in CHANGES.md. Keep the check
path viewprobe, change only the signature root and corresponding ignore
path, and run one scan per signature tree with --calls and JSON output.
Use `ruby "$d/view_report.rb" viewprobe/sites.json base.json trial.json subset.json mail.json fullmail.json`.
The first log supplies the baseline. Compare diagnostic code, location,
header and multiplicity in every original template, including unaffected
ones. Each inserted method must be observed on its expected line.

| View types | Fields added | Missing methods flagged / 18 | Rejected to_s / 18 | Additional original diagnostics | Removed |
|---|---:|---:|---:|---:|---:|
| Baseline | 0 | 0 | 0 | 0 | 0 |
| Renderer | 11 | 18 | 0 | 6 | 0 |
| Exclude optional and incomplete arrays | 7 | 10 | 0 | 0 | 0 |
| Add conditional mail fields | 9 | 16 | 0 | 0 | 0 |
| Also keep two array containers | 11 | 18 | 0 | 0 | 0 |

Each scan has 130 pre-existing raw diagnostics on the original templates,
except the renderer alone with 136. A zero delta is not a clean bill of
health. The probes use a deliberately absent name and the subsets were
chosen after investigating the original diagnostics. There is no held-out
estimate of real-world precision. The array element types remain unknown.
The controller uses partition with a block. Ruby 4.0.10 enum.c:1094-1109
and 1139-1148 build two arrays. Receiver identity, the element type and
subsequent mutations are separate questions.

## Why a mailer parameter can be nil

Two optional fields accounted for all six extra diagnostics. The ordinary
app callers check that lookup returned a value. Preview callers can still
supply nil. Do not narrow the parameter. In the selected mailer methods
the argument is stored and a direct email_address send on that same
argument must finish before mail is called. A nil receiver with no such
method cannot reach that send's continuation. Rails 439aad5ac9b0
actionmailer/lib/action_mailer/base.rb:885-903,988-997,1012-1025 invokes
the usual template rendering after the arguments are ready.

The trial strengthens the view only under three residual conditions.
Every read of the selected field in that view class is reached through
the matched action after that call. Nil cannot respond to the address send.
The value remains unchanged through evaluation, callbacks, assignment to
the view and its reads. Verify alternate dispatch, dynamic lookups and
uncompiled templates separately. mail_test.rb shows how a callback can
clear the field even after a valid send. No whole-app proof follows.

## Second trial on included modules

Use mixins.rb instead of renderer.rb in another fresh offline copy. Move
the cached results.json aside before generation. It checks the two module
source digests in turbo-rails 41afa4b3e4fb, app/channels/turbo/streams/
stream_name.rb:5-31 and broadcasts.rb:1-131. Neither text contains a
direct instance variable access. The additional frame assumption rules
out indirect writes by these modules and their callbacks. Keep the other
possible writers, untyped writes and early nil in the decision.

Against the renderer alone this run changed six more slots, all optional
fields in _views.rbs. Total untyped was 1,125. The same probe protocol
applied to these six additions detected 23/23 absent methods, up from
0/23. It rejected no to_s calls but added five missing-method diagnostics
to the original templates. Those views rely on callbacks, including
actions with conditional redirects. Keep the second trial disabled.
Merely narrowing all six types would erase the possible early nil.

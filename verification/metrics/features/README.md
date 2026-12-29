# Which features a target confirmed

Each file here is one Rails feature ([the form](../README.md#add-a-feature-or-move-it-forward)). This page says when a target's name goes into `checked_on`, and why the other features of Writebook and Lobsters do not have it.

## When a target counts

A run of the portable check on the target (`bash verification/targets/run.sh TARGET OUTPUT`, or the `pipeline-TARGET` artifact of the Targets workflow) has to show all of these, for every model that the feature lists:

- the contract's plan is resolved on the target's lock (`contracts/NAME/plan.json`), so each line it stands on is there;
- its conformance ran on the target's gems, where it has one (`evidence/NAME_conformance.json`);
- where the contract reads the application's own code, its report holds at least one row (`contracts/NAME/report.json`);
- the target calls the feature under `app/` or `lib/`.

A contract that stands and types nothing in the target confirms nothing, so such a target is left out.

## What did not stand

From the Targets run of 2026-12-29, sigfactory `6b29676`, Writebook `45422f2` and Lobsters `264d589` with its patch. A feature that is not named here is confirmed, is not called by the target, or has no model.

| Feature | Writebook | Lobsters |
| --- | --- | --- |
| `action_callbacks` | A line it stands on is written another way in this Rails: the terminator of the callbacks is a constant | No controller has the shape it reads: one `before_action`, right below `ApplicationController` |
| `blank`, `html_safe` | Lines of `Time#-` and `try` are written another way in this Rails | Confirmed |
| `concerns` | No concern has the shape it reads: an `included` block with one ordered scope | The same |
| `enums` | No enum has the shape it reads | Not called |
| `global_id` | Its conformance needs railties installed as a gem, and Writebook takes Rails from git. Writebook calls `locate_signed`, which the contract does not type | Not called |
| `has_many` | No association has an extension, which the contract types | The same |
| `has_one` | No `has_one` has the shape it reads: no option but a literal `class_name:` | The same |
| `redirects` | Lines of Action Pack, Active Support, and Rack that it stands on are not there in this lock, so `writebook` left the file with this run. `RedirectAssertions` stands | No integration test makes the assertions that `RedirectAssertions` reads. `Redirects` stands |
| `route_helpers` | Confirmed | It stands and types one helper, too few to confirm the feature |
| `status_codes` | Confirmed | Its check is a script of its own, which this run does not hold |
| `transactions` | `with_lock` hands the transaction to its block in this Rails, and the contract says that the block gets nothing | Confirmed |
| `view_helpers` | Lines of the tag and URL helpers are written another way in this Rails | Confirmed |

Writebook locks an unreleased Rails (8.2.0.alpha). A contract that stops there is right to stop: it types the methods of the releases it was read on, and `with_lock` shows that a changed line can change a type.

These features gained a model after that run, so no run holds every model of theirs yet: `aggregates`, `bulk_writes`, `cache`, `callbacks`, `jobs`, `number_helpers`, `secure_password`, `text_helpers`, `time_helpers`, and `validations`. The next Targets run on main shows them.

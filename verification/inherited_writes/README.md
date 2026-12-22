# Replay inherited method changes in Shop

Run this regression suite from the root of the **candidate** checkout.
It loads that checkout's test helper, generator and optional Lean producer.
Use the project's test dependencies, the Shop bundle and a writable temporary
directory. The suite boots isolated Shop copies and creates temporary databases.

To use the same test file across revisions, fetch the evidence branch once
and extract the pinned file. Keep the candidate checkout in place.

```sh
git fetch origin research/verify-inherited-writes
probe=$(mktemp)
git show 4ebf95ab81b23548ddd7bb69ce746f42990e6f21:verification/inherited_writes/replay.rb > "$probe" || exit 1
git rev-parse HEAD
SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest "$probe" -v
SIGFACTORY_CHECKER=steep bundle exec ruby -Itest "$probe" -v
```

With the project's Lean toolchain available, run the same cases with fresh
per-method reports. Append `-n /callers/` or `-n /incomplete/` to isolate a failure.

```sh
REPLAY_LEAN=1 SIGFACTORY_CHECKER=scarp bundle exec ruby -Itest "$probe" -v
```

Record each command's exit status and candidate SHA separately. Expect six
cases in each full run. A failed boot, failed producer or missing report is
an execution failure. Inspect the failing assertion before attributing a
failure to stale types.

## What the cases distinguish

| Change after eager loading | Expected observation |
| --- | --- |
| Parent defines an instance method | Coupon and GiftCoupon lose the old save! contract. The dependent update! contract is withdrawn. |
| Parent defines a singleton method | Both count signatures lose the Integer contract. |
| A concern's ClassMethods module changes | The class method changes on direct hosts and through the parent of GiftCoupon. |
| Either class-method case with Comparable included | Incomplete mixin facts must not obscure the parent. |
| Edit and restore a caller fixture with inference enabled | Two affected callers lose Integer on edit and regain it on restore. A caller using Comment retains Integer. |

The Comparable row covers two cases. The fixtures expect untyped fallback
for the affected methods. If a candidate derives a more precise result,
review it against both the pre-install and post-install calls.

The report checks contract selection and emission given the Ruby bridge's
inputs. The runtime observations and inferred caller checks are empirical.
The caller fixture recomputes the underlying contract report at each stage
and compares the restored rows. This does not establish sound incremental
reuse or prove which Ruby implementation every future call reaches.

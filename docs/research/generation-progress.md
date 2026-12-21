# Generation evidence and open questions

## 21 December 2026

The [four-app sample](https://github.com/meganemura/sigfactory/actions/runs/50730678019)
used the same lib tree (10a5fa49), Gemfile.lock and target pins as main
5fb91ca8. This was a measurement branch run. Recheck all three inputs
before carrying this baseline forward.

| Application | Default typed slots | With body inference | Default typed calls |
| --- | ---: | ---: | ---: |
| Lobsters 264d5897 | 7/1483 | 410/1483 | 6552/9892 |
| CodeTriage b1041cb9 | 23/675 | 153/675 | 1328/2116 |
| Campfire 8a58768a (partial) | 27/1523 | 61/1523 | 3220/5254 |
| Writebook 45422f2d | 6/864 | 168/864 | 2330/3322 |

After init, the app and lib inventory yielded 63/2634 returns,
0/1360 parameters and 0/551 distinct assigned instance variables.
The pooled count is 63/4545. With types_from_bodies the same inventory
gave 672 returns, 22 parameters and 98 variables (792/4545).
A known outer type counts even if the element type is unknown. Calls
include error and untyped calls in their denominator. Keep the partial
row visible. No complete four-app estimate follows from this run.
Verified methods require their own generated-method denominator.
Proof coverage, adjudicated false findings, elapsed time and peak RSS
need matched measurements before claiming a change in those metrics.

## Decisions

* First investigate the gap of 729 slots between settings. Find the
  subset of body results with stable dispatch and checked dependencies.
  Enabling the full switch would also expose conditional assumptions.
* [Argument tracing](2026-12/21-argument-origins.md) found 52 blocked
  Campfire parameters downstream of block inputs. Forty-five of these
  depend on receiver types at just 17 sites. Keep hypothetical yields
  out of shipped signatures until the block invocation and element
  contracts hold. Check the [catalog](verification-catalog.md) for
  preconditions before reusing a proof.
* [Format selection](2026-12/17.md) has a large historical return gain.
  A counterexample rules out enabling the experiment as written.

For the last point, FormatArms with the MimeResponds declaration selected
infers String for this synthetic method.

```ruby
def index
  respond_to { |format| format.instance_exec { html { 42 }; "x" } }
end
```

Run the selection separately with Action Pack at 439aad5a.

```ruby
require "action_controller"
collector = ActionController::MimeResponds::Collector.new([])
collector.instance_exec { html { 42 }; "x" }
collector.negotiate_format(ActionDispatch::Request.new("HTTP_ACCEPT" => "text/html"))
p collector.response.call # 42
```

The outer block executes while registering a different block. A proof
needs to identify the registration method, rule out receiver replacement
and hidden registrations, and account for variant dispatch, nil and
exceptional exits. The verification question remains open. Next measure
plain zero-argument registrations under a restricted selector set and
count which results still rely on conditional render contracts.

# A format registration can escape later

Verify's 88537d96 reproduces an action where a collector yields its
stored Proc to define_method on another object. The write then reaches
two receivers. On ab8099cd a registration followed by save(format)
already failed the new regression because the scan kept the prefix.

For SIGFACTORY_RESPONSE_BLOCKS=1, allow nested writes to stay local
only when all statements are known registrations or simple literal
ivar writes. Check every collector read by node identity, including
reads in closures. Reject variant parameters and direct binding or
eval. Keep the original outer block rule under the controller premise.
A binding can also trigger the existing global veto.

Reproduce with bundle exec ruby -Itest test/response_blocks_test.rb
and ruby -Ilib /tmp/response_escape.rb PATH_TO_LOBSTERS
using verification/metrics/response_escape.rb from 88537d96.
Stable dispatch and absence of indirect binding or Proc exposure
are still external assumptions. Keep this experiment off by default.

The 8 tests passed with 56 assertions. Targeted Steep passed. Rails
executed the Proc on both objects and the analyzer retained the @tag
veto. On Lobsters 264d5897 the prefix scan had 110 blocks and the new
scan has 109, retaining 44 write occurrences including duplicates. The
new scan and Verify's additional screen agree on counts and vetoes
across 139 sources. The prior joint estimate of 29 slots still needs
a matched run. No default gain is claimed.
Full scarp check --severity-level=hint --jobs=2 passed.

## Narrowing the proof obligations

Follow-up on 686e63de. ResponseCertificate.receiver at 314ea9cf
depends on sound effect summaries. Ruby can recover the collector
with send(:eval, "format") and other.instance_eval("format") without
a lexical read. The former already produced a global veto in the
fixture. The registration classifier itself now rejects the full
observer set from that experiment. It also skips sites inside blocks
and lambdas since the enclosing receiver may have changed before
respond_to even runs.

Adopt the smaller surface of c223ff5b. Accept only direct HTML, JSON
and RSS registrations, no other outer statements, and at least one
literal handler. Reject the entire site on failure. The earlier
allowance for outer literal writes no longer applies. The controller
dispatch and indirect capture premises remain open.

Run the same unit test and response_escape.rb from 314ea9cf. Run
response_footprint.rb from c223ff5b with response_screen.rb
beside it and the checkout on the Ruby load path. Nine unit tests
passed with 72 assertions. Both Rails transfer examples now retain
the named veto, and the eight syntax controls passed.

The Lobsters run kept 22 unique writes in 139 files (15 HTML, six
RSS, one JSON). Named vetoes fell from 11 to three when enabled.
Allowing just HTML and JSON kept 12 sites, HTML and RSS kept five.
A mixed registration needs every format to qualify, even when one
arm accounts for no writes. Banning any handler containing a nested
block kept 16 sites. The implementation instead continues to treat
writes inside nested blocks separately. These are source counts only.

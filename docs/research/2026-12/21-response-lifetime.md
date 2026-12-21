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

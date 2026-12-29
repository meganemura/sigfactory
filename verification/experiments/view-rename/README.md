# Experimental view and rename probes

These are research scripts for an isolated disposable container without
network access or credentials. Never apply header.patch to a shared install.
It uses fixed files in a fresh private /tmp. No application data is included.

With Ruby and Prism, run ruby source_spec.rb and ruby guard_spec.rb here.
Mount this directory at /ren for the remaining scripts. They assume a
preinstalled Ruby toolchain, /tydy, /runtime and a private /cache.
Run bash /ren/view-fixture for the synthetic host override. A test host
returning an integer can leave the inferred string unchanged. Reject
changes in owner, visibility or signature. The filters cannot exclude
all runtime metaprogramming.

For a full comparison, supply the existing /driver, /app, /out, /gems and
a baseline auto.tar containing checked and compiled with check_tests enabled.
Use the exact scarp calls JSON as auto-exact.json. In a disposable copy
with the patch applied, scoped uses eligible.rb to whitelist headers.
Compare scoped.tar with scoped-review in a fresh container. A clean
signature diagnostic alone establishes no improvement in rename coverage.

For test doubles, auto-review expects a baseline refs file, /verification
and after.tar containing asked (method list) and n (denominator).
Keep the order of auto-refs fixed. Run paired INDEX in a fresh container
per complete candidate, then paired-test INDEX separately with clean
pinned sources at /pin and paired-test.rb at /out/paired-test.rb.
Require passing baseline and renamed tests, full trace coverage and
matching owners. A written rename followed by NoMethodError and an empty
trace is unresolved. Compare the unchanged control before attributing it
to the rewrite. Never count an unobserved call as verified.

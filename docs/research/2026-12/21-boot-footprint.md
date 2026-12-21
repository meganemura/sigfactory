# Recovering initializer method names

The selector experiment ee708e6e failed closed on two initializer
prepends. In a partial Campfire 8a58768a test boot one module had
no namespace and one had no listed methods. Runtime reflection found
two private methods on one and one public method on the other.

SIGFACTORY_BOOT_FOOTPRINT=1 requests fresh boot evidence for the join
selector experiment. Keep COMPACT_JOIN, JOIN_SELECTOR and LOOKUP_PREMISE
enabled with the SIGFACTORY_ prefix for this comparison. It scans
simple module headers, avoids pending autoloads, and requires a module
with no other ancestors, no own singleton methods, native Module hooks
and initializer-local instance methods. Unsupported method names
exclude the entire module. The caller checks the exact source list
against the observed list, including private methods. A known prepend
receiver alone does not establish what the module contributes.

This is experimental. We assume constant identity, standard reflection
and stable dispatch after boot. Module replacement, hidden undef entries,
altered hooks or changes to the constants during initialization can
invalidate the inference. The general lookup path gets no new evidence
from this switch. Verify would need to address the composition of these
assumptions before promotion.

The 213-file local census with separately collected method rows went
from zero to one admitted selector and three candidate String exits.
These are eligibility counts only. Focused selector and reflection tests
passed 114 assertions in 11 tests. No default improvement is claimed.

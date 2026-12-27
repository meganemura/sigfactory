# Trace replacement values

Trial 5 withdrew three concrete types after checking test substitutions.
In trial 6, independent review found two incorrect positions in a frozen draft.
The apps and test frameworks differed. These counts establish recurrence only.

In Shop, a test can replace `Courier.new` with a double that implements
`deliver`. If the test calls the reader while the replacement is active,
both the cached value and the reader result can be that double. Check the
receiver, setup order and lifetime of the replacement. A matching name alone
does not establish that it reaches either position.

Check every operation required by callers before proposing a shared interface.
Look for independent evidence for each implementation. Never use a passing
test or a type derived from the proposed interface as that evidence.

On the next comparable trial, count reachable replacements, missed positions
and positions left open. Revise the candidate if misses persist. Verify it on
a second app before treating it as established.

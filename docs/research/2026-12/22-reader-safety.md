# Reader safety and the cost of missing evidence

The first prototype measures exposure to a conservative refusal. It is
unsuitable for adoption. Main 9f20e675 includes the escaped writer fix.
The experiment in b6cf05bc adds SIGFACTORY_READER_SAFETY=1 at generation.
Unset keeps the existing rules. Use separate fresh roots. From 57ce5772
the results key also covers the switch and extra source inventory.

## What counts as evidence

The same check consumes expanded readers, slots, writers and dispatch
dependencies. Plain literals, local binding, plain truth tests and direct
writes to unrelated self slots require safe children. A literal attribute
macro additionally requires a trusted stock implementation and inert
definition hooks. Only fragment tests supply those premises. An unknown
call may affect a different receiver through aliases. Implicit dispatch
includes case equality. A missing proof must not manufacture a grouping
operation. Preserve the existing grouping, lookup and boot checks.

The prototype cannot certify load coverage and hooks for an application.
Even a clean fragment therefore loses protected declarations in app mode.
Do not enable by default. A boot snapshot cannot prove a class reopening.
An inherited hook can run before the body, then the old binding can be
restored. Autoload can also restore that same class. Verify reproduced both.
Even a single witnessed execution would require evidence before lookup,
inert observation and identity through exit. General use requires that
evidence for every reachable execution.

## Local paired runs

Ruby 3.4.10, test SQLite, no collection, body inference enabled, fresh
generation per setting. Compare generated def lines, own results by slot
identity and Scarp calls by file, span, selector and node on app/lib.
These local copies are not the official Targets benchmark.

| Application | Changed generated def lines | Lost own return / parameter / ivar slots | Typed calls off → on | Lost / gained calls |
| --- | ---: | --- | --- | --- |
| Writebook | 42 | 37 / 0 / 0 | 2324 → 2324 of 3322 | 0 / 0 |
| Campfire | 7 | 0 / 0 / 0 | 3248 → 3192 of 5254 | 56 / 0 |

Writebook lost 18 returns via head, 14 via redirect_to and five through
other callers. Campfire lost 17 add and 12 headers calls among the 56.
No changed diagnostic locations on either run. Lobsters and CodeTriage
need booted runs. Relocated library-only copies exclude Rails contracts.

The first unsupported construct was a class or module in 118 of 143
Writebook files and 176 of 226 Campfire files. Counts overlap later
blockers and cannot predict recovered calls. Resolve load and definition
effects before claiming any recovery. Keep the default unchanged pending
all four comparisons, positive controls and independent replay.

Reproduce the bounded tests with bundle exec ruby -Itest
test/reader_safety_test.rb and bundle exec ruby -Itest
test/workspace_switches_test.rb. The Shop hook case compares generated
request signatures across the unset, enabled and unset sequence.

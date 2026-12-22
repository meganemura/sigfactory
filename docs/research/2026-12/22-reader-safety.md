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

## Isolating lost calls

Starting with the same generated Campfire baseline, replace one
declaration at a time with its experimental form and rerun Scarp on the
same call locations. Removing response alone loses 16 typed calls,
errors 17, Rails.application 20, Rails.configuration three, inbound_email
and mail zero each. Removing Application#config alone loses six. Together
with Rails.application it loses 20, so those six must not be counted
twice. These are sensitivity tests on generated RBS, not gem gains.

## Definition effects

Checking the owner of inherited is insufficient. Under Active Record
8.1.4.1 the entire inherited chain can belong to gems and Class, yet
ActiveRecord::Core::ClassMethods#inherited calls a method whose body is
provided by the app. Observed on Ruby 3.4.10 in an isolated process:

```ruby
require "active_record"
class Parent < ActiveRecord::Base
  def self.initialize_find_by_cache(...)
    $marker = 7
    super
  end
end
$marker = 0
class Child < Parent
end
raise unless $marker == 7
```

Any reusable hook summary must cover outgoing dispatch and invalidation
by such overrides. No header exemption follows from a gem source path.
Plain parentheses, grouping begin and short-circuit truth tests can be
checked by recursively checking all children in the original parse.
Rescue, ensure, implicit matches, flip-flops and explicit negation remain
unresolved. The change moved a Campfire blocker from an and expression
to a nested call. Neither app gained a wholly accepted source file.

## Runtime controls and feasibility

All eight reconstructed attribute-writer forms changed the actual Rails
request to 7 in a booted Shop. Six use anonymous controller subclasses.
The other two install the writer via on_load and to_prepare in an
initializer outside the checked files. A separate anonymous class shows
that installing method_added as an attribute reader can cause an arity
exception after the next method is already installed. Require names
disjoint from the Class and Module installation surfaces in the fragment harness.
Application mode still has no stock-macro certificate.

Even disregarding all class headers and bare attribute macros, the
app/lib/config inventory has other call nodes in 183/188 Lobsters files,
94/115 CodeTriage files, 220/230 Campfire files and 139/144 Writebook
files. This counts syntax, not harmful effects. A header rule on its own
cannot recover a reader from this application-wide refusal.

## Decision after the four-app replay

Stop the application-wide prototype. Keep the evidence, without enabling
the switch or integrating the branch. It does not establish application
load coverage for any positive control. One more syntax rule cannot
restore a reader in any of the four applications. The remaining main
counterexamples and dependent contracts stay open.

Independent replay of b6cf05bc against its own unset baseline, Scarp,
fresh facts in all 16 runs, identical files within each pair. Off and on
below refer to body inference. Each cell compares the reader switch
unset to enabled. These local checkouts are not the published Targets
series. The later fragment and cache revisions were not measured here.

| App | Typed calls off | Typed calls on | Own typed slots on | Typed declarations lost off / on | Reported lines on |
| --- | ---: | ---: | ---: | ---: | ---: |
| CodeTriage | 1311 → 1278 | 1394 → 1361 | 134 → 121 | 19 / 32 | 86 → 72 |
| Writebook | 2253 → 2253 | 2324 → 2324 | 181 → 144 | 3 / 40 | 100 → 100 |
| Campfire | 3240 → 3184 | 3248 → 3192 | 45 → 45 | 7 / 7 | 143 → 143 |
| Lobsters | 6626 → 6281 | 6739 → 6393 | 441 → 339 | 21 / 123 | 225 → 225 |

No typed declaration was gained. The total loss was 434 typed calls
with body inference off and 435 on, plus 152 own slots on. The earlier
42 changed Writebook lines include signature changes and are a different
measure from 40 lost typed declarations. Fewer reported lines do not
establish a reduction in false findings. The difference between body
inference on and off alone hides most of the loss (275 → 274).

A successor needs positive evidence bounding effects for an individual
reader including aliases, callbacks and hook dependencies. With inference
off, flash, errors and Rails.application account for 133, 88 and 86 of
the 434 lost calls. This identifies exposure, not recoverable gains.
